{ lib, pkgs, ... }:

let
  x11Env = ''
    export DISPLAY="''${DISPLAY:-:0}"
    uid="$(id -u)"
    for f in "''${XAUTHORITY:-}" "/run/user/$uid/Xauthority" "/run/user/$uid/lyxauth" "$HOME/.Xauthority"; do
      if [ -n "$f" ] && [ -r "$f" ]; then
        export XAUTHORITY="$f"
        break
      fi
    done
  '';

  x99ResCtl = pkgs.writeShellApplication {
    name = "x99-res-ctl";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.systemd
      pkgs.xrandr
    ];
    text = ''
      ${x11Env}
      OUTPUT="$(xrandr --query 2>/dev/null | awk '/ connected/{print $1; exit}' || true)"
      OUTPUT="''${OUTPUT:-HDMI-0}"
      state_file="''${XDG_RUNTIME_DIR:-/tmp}/tigervnc-picom-was-active"

      case "$(basename "$0")" in
        x99-res-x200)
          if command -v nvidia-settings >/dev/null 2>&1; then
            nvidia-settings --assign CurrentMetaMode="$OUTPUT: 1920x1080 {ViewPortIn=1280x800, ViewPortOut=1920x1080+0+0}" >/dev/null 2>&1 || true
          else
            xrandr --output "$OUTPUT" --mode 1280x800 >/dev/null 2>&1 || true
          fi
          if systemctl --user is-active --quiet picom 2>/dev/null; then
            touch "$state_file"
            systemctl --user stop picom 2>/dev/null || true
          else
            rm -f "$state_file"
          fi
          printf 'Resolução ajustada para 1280x800 na saída %s.\n' "$OUTPUT"
          ;;
        x99-res-restore)
          if command -v nvidia-settings >/dev/null 2>&1; then
            nvidia-settings --assign CurrentMetaMode="$OUTPUT: 1920x1080 {ViewPortIn=1920x1080, ViewPortOut=1920x1080+0+0}" >/dev/null 2>&1 || true
          else
            xrandr --output "$OUTPUT" --preferred >/dev/null 2>&1 || true
          fi
          if [ -f "$state_file" ]; then
            rm -f "$state_file"
            systemctl --user start picom 2>/dev/null || true
          fi
          printf 'Resolução restaurada para 1920x1080 na saída %s.\n' "$OUTPUT"
          ;;
      esac
    '';
  };

  x99ResTools = pkgs.runCommand "x99-res-tools" { } ''
    mkdir -p "$out/bin"
    ln -s ${lib.getExe x99ResCtl} "$out/bin/x99-res-x200"
    ln -s ${lib.getExe x99ResCtl} "$out/bin/x99-res-restore"
  '';

  x0vncserverRunner = pkgs.writeShellApplication {
    name = "x0vncserver-run";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.tigervnc
    ];
    text = ''
      ${x11Env}
      SECURITY_ARGS=("-SecurityTypes" "None")
      for pf in "''${XDG_CONFIG_HOME:-$HOME/.config}/tigervnc/passwd" "$HOME/.vnc/passwd"; do
        if [ -f "$pf" ]; then
          SECURITY_ARGS=("-PasswordFile" "$pf" "-SecurityTypes" "VncAuth,TLSVnc")
          break
        fi
      done

      exec x0vncserver \
        -display "$DISPLAY" -rfbport 5900 -AlwaysShared \
        -FrameRate 30 -PollingCycle 30 -CompareFB 1 -MaxProcessorUsage 50 \
        "''${SECURITY_ARGS[@]}"
    '';
  };
in
{
  environment.systemPackages = [
    pkgs.tigervnc
    x99ResTools
  ];

  systemd.user.services.x0vncserver = {
    description = "TigerVNC X0VNCServer (Direct X11 Display Sharing)";
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = lib.getExe x0vncserverRunner;
      Restart = "on-failure";
      RestartSec = 3;
    };
  };
}
