_:

{
  hm.modules.common =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.chromeWebApps;

      webAppType = lib.types.submodule (
        { name, ... }:
        {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "Nome exibido no arquivo .desktop.";
            };

            url = lib.mkOption {
              type = lib.types.str;
              description = "URL aberta em modo aplicativo (--app=URL).";
            };

            comment = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Descrição curta no .desktop (Comment).";
            };

            icon = lib.mkOption {
              type = lib.types.str;
              default = "google-chrome";
              description = "Ícone do tema XDG ou caminho absoluto.";
            };

            categories = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [
                "Network"
                "WebBrowser"
              ];
              description = "Categorias XDG do .desktop.";
            };

            wmClass = lib.mkOption {
              type = lib.types.str;
              default = "webapp-${name}";
              description = "WM_CLASS (--class / StartupWMClass) para regras de janela no dwm.";
            };

            isolatedProfile = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Se true, usa --user-data-dir dedicado em XDG_DATA_HOME/webapps/<id>.";
            };

            extraArgs = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Flags adicionais repassadas ao google-chrome.";
            };
          };
        }
      );

      chromeBin = lib.getExe config.programs.google-chrome.finalPackage;

      mkLauncher =
        id: app:
        let
          profileArg = lib.optional app.isolatedProfile "--user-data-dir=${config.xdg.dataHome}/webapps/${id}";
          args = [
            "--app=${app.url}"
            "--class=${app.wmClass}"
          ]
          ++ profileArg
          ++ app.extraArgs;
        in
        pkgs.writeShellScriptBin id ''
          exec ${lib.escapeShellArg chromeBin} ${lib.escapeShellArgs args} "$@"
        '';

      launchers = lib.mapAttrs mkLauncher cfg;

      desktopEntries = lib.mapAttrs (id: app: {
        inherit (app) name;
        inherit (app) comment;
        exec = "${launchers.${id}}/bin/${id} %U";
        inherit (app) icon;
        terminal = false;
        type = "Application";
        inherit (app) categories;
        settings = {
          StartupWMClass = app.wmClass;
        };
      }) cfg;
    in
    {
      options.programs.chromeWebApps = lib.mkOption {
        type = lib.types.attrsOf webAppType;
        default = { };
        description = ''
          Web apps declarativos unificados baseados no Google Chrome (--app=URL).
          Cada entrada gera um lançador minimalista no PATH (dmenu/terminal) e um
          arquivo .desktop próprio em ~/.local/share/applications/.
        '';
      };

      config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        programs.chromeWebApps = {
          atk-hub = {
            name = "ATK Hub";
            url = "https://v3-hub.atk.store/";
            comment = "Configurador WebHID para mouses ATK / Attack Shark";
            icon = "input-mouse";
            categories = [
              "Settings"
              "HardwareSettings"
            ];
          };
        };

        home.packages = lib.attrValues launchers;
        xdg.desktopEntries = desktopEntries;
      };
    };
}
