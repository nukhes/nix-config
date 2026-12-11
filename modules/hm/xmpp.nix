{ lib, ... }:

let
  # ============================================================================
  # Configuração Declarativa XMPP (Single Source of Truth)
  # ============================================================================
  secrets = ../../secrets;
  secretRelPath = "xmpp/nukhes/password.age";
  secretFile = "${secrets}/${secretRelPath}";
  hasSecret = builtins.pathExists secretFile;

  accountJid = "nukhes@xmpp.social.br";
  accountNick = "nukhes";
  mucRooms = [
    "geral@conference.xmpp.eco.br"
    "brasil@conference.jabber.org"
    "linux@conference.xmpp.eco.br"
    "xsf@muc.xmpp.org"
    "chat@conference.jabber.org"
  ];
in
{
  # ============================================================================
  # 1. Camada NixOS: Secret Service (GNOME Keyring + PAM/ly) e segredo agenix
  # ============================================================================
  nixos.modules.common = _: {
    # Habilita o daemon GNOME Keyring (Secret Service API org.freedesktop.secrets,
    # portal Secret XDG e integração PAM via `login`, herdada pelo display manager `ly`).
    services.gnome.gnome-keyring.enable = true;

    # Descriptografa a senha XMPP com a chave SSH padrão do host
    # (/etc/ssh/ssh_host_ed25519_key, configurada em modules/nixos/user.nix).
    # Guardado por `hasSecret` (mesmo padrão de modules/nixos/syncthing.nix) para
    # não quebrar o rebuild antes de o arquivo .age ser criado com `agenix -e`.
    age.secrets.xmpp-password = lib.mkIf hasSecret {
      file = secretFile;
      owner = "user";
      group = "user";
      mode = "0400";
    };
  };

  # ============================================================================
  # 2. Camada Home Manager (Linux): Dino + provisionamento idempotente
  # ============================================================================
  hm.modules.common =
    {
      config,
      pkgs,
      osConfig ? null,
      ...
    }:
    let
      passwordPath =
        if osConfig != null && (osConfig.age.secrets ? xmpp-password) then
          osConfig.age.secrets.xmpp-password.path
        else
          "/run/agenix/xmpp-password";

      mucRoomsFile = pkgs.writeText "dino-mucs.json" (builtins.toJSON mucRooms);

      # Script idempotente para provisionar a conta e os favoritos MUC no SQLite
      # local do Dino ($XDG_DATA_HOME/dino/dino.db):
      #   - Lê a senha apenas em runtime a partir de `passwordPath` (nunca entra na /nix/store)
      #   - Usa parâmetros SQLite (?) e nunca expõe a senha em argumentos de processo
      #   - Não cria `_meta`, permitindo que o Qlite (v29) do Dino crie todas as
      #     demais tabelas, índices e triggers FTS na primeira execução
      #   - Nunca sobrescreve histórico de mensagens, conversas existentes ou `omemo.db`
      #   - Rastreia salas já semeadas em `.nix-seeded-mucs` para não reforçar entrada
      #     caso você decida sair de alguma sala manualmente no futuro
      dinoProvision = pkgs.writers.writePython3Bin "dino-provision" { } ''
        import json
        import os
        import secrets
        import sqlite3
        import sys
        import time
        from pathlib import Path

        ACCOUNT_JID = ${builtins.toJSON accountJid}
        ACCOUNT_NICK = ${builtins.toJSON accountNick}
        PASSWORD_FILE = Path(${builtins.toJSON passwordPath})
        MUC_ROOMS_FILE = Path(
            "${mucRoomsFile}"
        )
        MUC_ROOMS = json.loads(MUC_ROOMS_FILE.read_text(encoding="utf-8"))

        DEFAULT_DATA_HOME = ${builtins.toJSON config.xdg.dataHome}
        DATA_HOME = Path(os.environ.get("XDG_DATA_HOME") or DEFAULT_DATA_HOME)
        DINO_DIR = DATA_HOME / "dino"
        DB_PATH = DINO_DIR / "dino.db"
        SEEDED_FILE = DINO_DIR / ".nix-seeded-mucs"


        def read_password(path: Path) -> str | None:
            if not path.is_file():
                return None
            try:
                content = path.read_text(encoding="utf-8").rstrip("\r\n")
            except OSError as exc:
                print(
                    f"[xmpp] Aviso: não foi possível ler {path}: {exc}",
                    file=sys.stderr,
                )
                return None
            return content if content else None


        def load_seeded(path: Path) -> set[str]:
            if not path.is_file():
                return set()
            return {
                line.strip()
                for line in path.read_text(encoding="utf-8").splitlines()
                if line.strip()
            }


        def save_seeded(path: Path, rooms: set[str]) -> None:
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                for room in sorted(rooms):
                    fh.write(f"{room}\n")


        def main() -> int:
            password = read_password(PASSWORD_FILE)
            if password is None:
                print(
                    f"[xmpp] Segredo ausente ou ilegível em {PASSWORD_FILE}; "
                    "pulando provisionamento do Dino."
                )
                return 0

            DINO_DIR.mkdir(parents=True, exist_ok=True)
            os.chmod(DINO_DIR, 0o700)

            seeded = load_seeded(SEEDED_FILE)
            now = int(time.time())

            conn = sqlite3.connect(str(DB_PATH), timeout=5.0)
            try:
                os.chmod(DB_PATH, 0o600)
                conn.execute("PRAGMA busy_timeout = 5000")

                # DDL fiel ao Qlite.Database v29 do Dino 0.5.1 (database.vala).
                # Não tocamos em `_meta`: na primeira abertura, o Dino vê
                # `old_version == -1`, executa `CREATE TABLE IF NOT EXISTS`
                # mantendo nossos registros intactos e registra `version = 29`.
                with conn:
                    conn.execute(
                        """
                        CREATE TABLE IF NOT EXISTS account (
                            id INTEGER PRIMARY KEY AUTOINCREMENT,
                            bare_jid TEXT NOT NULL UNIQUE,
                            resourcepart TEXT,
                            password TEXT,
                            alias TEXT,
                            enabled INTEGER,
                            roster_version TEXT,
                            mam_earliest_synced INTEGER
                        )
                        """
                    )
                    conn.execute(
                        """
                        CREATE TABLE IF NOT EXISTS jid (
                            id INTEGER PRIMARY KEY AUTOINCREMENT,
                            bare_jid TEXT NOT NULL UNIQUE
                        )
                        """
                    )
                    conn.execute(
                        """
                        CREATE TABLE IF NOT EXISTS conversation (
                            id INTEGER PRIMARY KEY AUTOINCREMENT,
                            account_id INTEGER NOT NULL,
                            jid_id INTEGER NOT NULL,
                            resource TEXT,
                            active INTEGER,
                            active_last_changed INTEGER NOT NULL DEFAULT 0,
                            last_active INTEGER,
                            type INTEGER,
                            encryption INTEGER,
                            read_up_to INTEGER,
                            read_up_to_item INTEGER NOT NULL DEFAULT -1,
                            notification INTEGER,
                            send_typing INTEGER,
                            send_marker INTEGER,
                            pinned INTEGER DEFAULT 0
                        )
                        """
                    )

                    row = conn.execute(
                        "SELECT id, password FROM account WHERE bare_jid = ?",
                        (ACCOUNT_JID,),
                    ).fetchone()

                    if row is None:
                        resourcepart = f"dino.{secrets.token_hex(4)}"
                        cur = conn.execute(
                            """
                            INSERT INTO account (
                                bare_jid, resourcepart, password, alias, enabled
                            )
                            VALUES (?, ?, ?, ?, 1)
                            """,
                            (ACCOUNT_JID, resourcepart, password, ACCOUNT_NICK),
                        )
                        account_id = cur.lastrowid
                    else:
                        account_id, current_password = row
                        if current_password != password:
                            conn.execute(
                                "UPDATE account SET password = ? WHERE id = ?",
                                (password, account_id),
                            )

                    # Pré-semeia cada MUC (Conversation.Type.GROUPCHAT = 1)
                    # com apelido `nukhes` se ainda não foi semeado/criado.
                    for room_jid in MUC_ROOMS:
                        if room_jid in seeded:
                            continue

                        conn.execute(
                            "INSERT OR IGNORE INTO jid (bare_jid) VALUES (?)",
                            (room_jid,),
                        )
                        jid_id = conn.execute(
                            "SELECT id FROM jid WHERE bare_jid = ?",
                            (room_jid,),
                        ).fetchone()[0]

                        existing_conv = conn.execute(
                            """
                            SELECT id FROM conversation
                            WHERE account_id = ? AND jid_id = ? AND type = 1
                            """,
                            (account_id, jid_id),
                        ).fetchone()

                        if existing_conv is None:
                            conn.execute(
                                """
                                INSERT INTO conversation (
                                    account_id,
                                    jid_id,
                                    resource,
                                    active,
                                    active_last_changed,
                                    last_active,
                                    type,
                                    encryption,
                                    read_up_to_item,
                                    notification,
                                    send_typing,
                                    send_marker,
                                    pinned
                                )
                                VALUES (?, ?, ?, 1, ?, ?, 1, 0, -1, 0, 0, 0, 0)
                                """,
                                (account_id, jid_id, ACCOUNT_NICK, now, now),
                            )

                        seeded.add(room_jid)

                save_seeded(SEEDED_FILE, seeded)
            finally:
                conn.close()

            return 0


        if __name__ == "__main__":
            raise SystemExit(main())
      '';

      # Sincronizador idempotente de favoritos MUC no servidor XMPP (XEP-0402 PEP
      # Native Bookmarks com fallback para XEP-0048 Private XML Storage).
      #
      # Por que isso é importante no Dino 0.5.1?
      # Ao conectar, `MucManager.on_stream_negotiated` consulta os bookmarks no
      # servidor; se o nó de bookmarks já existir no servidor, o Dino sincroniza
      # as salas ativas a partir dele (`sync_autojoin_active`). Publicar apenas as
      # salas ausentes (sem remover favoritos existentes) garante auto-join confiável
      # em qualquer conta, nova ou já usada em outros clientes (Conversations, etc.).
      dinoSyncBookmarks =
        pkgs.writers.writePython3Bin "dino-sync-bookmarks"
          {
            libraries = with pkgs.python3Packages; [ slixmpp ];
          }
          ''
            import argparse
            import asyncio
            import json
            import os
            import sys
            from pathlib import Path

            import slixmpp
            from slixmpp.exceptions import IqError, IqTimeout
            from slixmpp.plugins.xep_0402.stanza import (
                Conference,
                NS as BOOKMARKS2_NS,
            )

            ACCOUNT_JID = ${builtins.toJSON accountJid}
            ACCOUNT_NICK = ${builtins.toJSON accountNick}
            PASSWORD_FILE = Path(${builtins.toJSON passwordPath})
            MUC_ROOMS_FILE = Path(
                "${mucRoomsFile}"
            )
            MUC_ROOMS = json.loads(MUC_ROOMS_FILE.read_text(encoding="utf-8"))

            DEFAULT_DATA_HOME = ${builtins.toJSON config.xdg.dataHome}
            DATA_HOME = Path(
                os.environ.get("XDG_DATA_HOME") or DEFAULT_DATA_HOME
            )
            DINO_DIR = DATA_HOME / "dino"
            SYNCED_FILE = DINO_DIR / ".nix-synced-bookmarks"


            def read_password(path: Path) -> str | None:
                if not path.is_file():
                    return None
                try:
                    content = path.read_text(encoding="utf-8").rstrip("\r\n")
                except OSError:
                    return None
                return content if content else None


            def load_synced(path: Path) -> set[str]:
                if not path.is_file():
                    return set()
                return {
                    line.strip()
                    for line in path.read_text(encoding="utf-8").splitlines()
                    if line.strip()
                }


            def save_synced(path: Path, rooms: set[str]) -> None:
                path.parent.mkdir(parents=True, exist_ok=True)
                os.chmod(path.parent, 0o700)
                fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
                with os.fdopen(fd, "w", encoding="utf-8") as fh:
                    for room in sorted(rooms):
                        fh.write(f"{room}\n")


            class BookmarkSyncClient(slixmpp.ClientXMPP):
                def __init__(
                    self, jid: str, password: str, pending_rooms: list[str]
                ):
                    super().__init__(jid, password)
                    self.pending_rooms = pending_rooms
                    self.synced_rooms: set[str] = set()
                    self.done = asyncio.Event()
                    self.failed = False

                    self.register_plugin("xep_0004")  # Data Forms
                    self.register_plugin("xep_0030")  # Service Discovery
                    self.register_plugin("xep_0048")  # Legacy Bookmarks
                    self.register_plugin("xep_0049")  # Private XML Storage
                    self.register_plugin("xep_0060")  # PubSub / PEP
                    self.register_plugin("xep_0163")  # PEP
                    self.register_plugin("xep_0402")  # PEP Native Bookmarks

                    self.add_event_handler("session_start", self.on_session_start)
                    self.add_event_handler("failed_all_auth", self.on_auth_failed)

                def on_auth_failed(self, _event) -> None:
                    print(
                        "[xmpp] Falha de autenticação ao sincronizar bookmarks.",
                        file=sys.stderr,
                    )
                    self.failed = True
                    self.disconnect()
                    self.done.set()

                async def _sync_xep0402(self) -> bool:
                    bare_jid = self.boundjid.bare
                    existing: set[str] = set()

                    try:
                        iq = await self["xep_0060"].get_items(
                            bare_jid, BOOKMARKS2_NS, timeout=15
                        )
                        for item in iq["pubsub"]["items"]["substanzas"]:
                            item_id = item.get("id")
                            if item_id:
                                existing.add(str(item_id).lower())
                    except IqError as exc:
                        if exc.condition != "item-not-found":
                            return False
                    except IqTimeout:
                        return False

                    publish_options = self["xep_0004"].make_form("submit")
                    publish_options.add_field(
                        var="FORM_TYPE",
                        ftype="hidden",
                        value="http://jabber.org/protocol/pubsub#publish-options",
                    )
                    publish_options.add_field(
                        var="pubsub#persist_items", value="true"
                    )
                    publish_options.add_field(var="pubsub#max_items", value="max")
                    publish_options.add_field(
                        var="pubsub#send_last_published_item", value="never"
                    )
                    publish_options.add_field(
                        var="pubsub#access_model", value="whitelist"
                    )

                    for room_jid in self.pending_rooms:
                        if room_jid.lower() in existing:
                            self.synced_rooms.add(room_jid)
                            continue

                        conf = Conference()
                        conf["autojoin"] = True
                        conf["nick"] = ACCOUNT_NICK

                        try:
                            await self["xep_0060"].publish(
                                bare_jid,
                                BOOKMARKS2_NS,
                                id=room_jid,
                                payload=conf,
                                options=publish_options,
                                timeout=15,
                            )
                            self.synced_rooms.add(room_jid)
                        except IqError:
                            # Alguns servidores rejeitam preconditions caso o nó
                            # já exista com outra config; tenta publicar sem options.
                            try:
                                await self["xep_0060"].publish(
                                    bare_jid,
                                    BOOKMARKS2_NS,
                                    id=room_jid,
                                    payload=conf,
                                    timeout=15,
                                )
                                self.synced_rooms.add(room_jid)
                            except (IqError, IqTimeout):
                                return False
                        except IqTimeout:
                            return False

                    return True

                async def _sync_xep0048(self) -> bool:
                    try:
                        result = await self["xep_0048"].get_bookmarks(
                            method="xep_0049", timeout=15
                        )
                        bookmarks = result["private"]["bookmarks"]
                    except (IqError, IqTimeout):
                        bookmarks = self["xep_0048"].stanza.Bookmarks()

                    existing = {
                        str(conf["jid"]).lower()
                        for conf in bookmarks["conferences"]
                        if conf["jid"]
                    }

                    changed = False
                    for room_jid in self.pending_rooms:
                        if room_jid.lower() not in existing:
                            bookmarks.add_conference(
                                room_jid,
                                ACCOUNT_NICK,
                                autojoin=True,
                            )
                            changed = True
                        self.synced_rooms.add(room_jid)

                    if changed:
                        try:
                            await self["xep_0048"].set_bookmarks(
                                bookmarks, method="xep_0049", timeout=15
                            )
                        except (IqError, IqTimeout):
                            return False

                    return True

                async def on_session_start(self, _event) -> None:
                    try:
                        ok = await self._sync_xep0402()
                        if not ok:
                            ok = await self._sync_xep0048()
                        if not ok:
                            self.failed = True
                    finally:
                        self.disconnect()
                        self.done.set()


            async def run_sync(force: bool) -> int:
                password = read_password(PASSWORD_FILE)
                if password is None:
                    print(
                        f"[xmpp] Segredo ausente em {PASSWORD_FILE}; "
                        "pulando sincronização de bookmarks."
                    )
                    return 0

                already_synced = set() if force else load_synced(SYNCED_FILE)
                pending = [r for r in MUC_ROOMS if r not in already_synced]
                if not pending:
                    return 0

                client = BookmarkSyncClient(ACCOUNT_JID, password, pending)
                client.connect()

                try:
                    await asyncio.wait_for(client.done.wait(), timeout=25.0)
                except asyncio.TimeoutError:
                    print(
                        "[xmpp] Timeout ao conectar em xmpp.social.br para "
                        "sincronizar bookmarks.",
                        file=sys.stderr,
                    )
                    client.disconnect()
                    return 1

                if client.synced_rooms:
                    merged = load_synced(SYNCED_FILE) | client.synced_rooms
                    save_synced(SYNCED_FILE, merged)

                return 1 if client.failed else 0


            def main() -> int:
                parser = argparse.ArgumentParser(
                    description="Sincroniza favoritos MUC no servidor XMPP."
                )
                parser.add_argument(
                    "--force",
                    action="store_true",
                    help="Revalida todos os bookmarks ignorando o cache local.",
                )
                args = parser.parse_args()
                return asyncio.run(run_sync(force=args.force))


            if __name__ == "__main__":
                raise SystemExit(main())
          '';
    in
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      # `pkgs.dino` no nixpkgs já inclui nativamente:
      #   - OMEMO (`libomemo-c`, `libgcrypt`, `qrencode`)
      #   - HTTP File Upload / XEP-0363 (`libsoup_3`)
      #   - TLS (`glib-networking`, `gnutls`)
      #   - OpenPGP (`gpgme`) e chamadas áudio/vídeo (`gstreamer`, `libnice`, `srtp`)
      home.packages = with pkgs; [
        dino
        libsecret # fornece `secret-tool` e bibliotecas do Secret Service
        dinoProvision
        dinoSyncBookmarks
      ];

      # Associa links `xmpp:` diretamente ao Dino
      xdg.mimeApps.defaultApplications = {
        "x-scheme-handler/xmpp" = [ "im.dino.Dino.desktop" ];
      };

      # Provisionamento idempotente local durante a ativação do Home Manager
      home.activation.dinoProvision = config.lib.dag.entryAfter [ "writeBoundary" ] ''
        run ${lib.getExe dinoProvision}
      '';

      # Sincroniza os bookmarks MUC no servidor XMPP uma vez quando houver rede,
      # sem bloquear o `nixos-rebuild switch` caso a máquina esteja offline.
      systemd.user.services.dino-sync-bookmarks = {
        Unit = {
          Description = "Sincroniza favoritos MUC do Dino no servidor XMPP (XEP-0402/XEP-0048)";
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = lib.getExe dinoSyncBookmarks;
          RemainAfterExit = true;
        };
        Install = {
          WantedBy = [ "default.target" ];
        };
      };
    };
}
