{ pkgs, ... }:

let
  xauthLookup = ''
    uid="$(id -u)"
    for f in "''${XAUTHORITY:-}" "/run/user/$uid/Xauthority" "/run/user/$uid/lyxauth" "$HOME/.Xauthority"; do
      if [ -n "$f" ] && [ -r "$f" ]; then
        export XAUTHORITY="$f"
        break
      fi
    done
  '';

  setX200Resolution = pkgs.writeShellApplication {
    name = "x99-res-x200";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      systemd
      xrandr
    ];
    text = ''
      ${xauthLookup}
      export DISPLAY="''${DISPLAY:-:0}"

      OUTPUT="$(xrandr --query 2>/dev/null | awk '/ connected/{print $1; exit}' || true)"
      OUTPUT="''${OUTPUT:-HDMI-0}"

      if command -v nvidia-settings >/dev/null 2>&1; then
        nvidia-settings --assign CurrentMetaMode="$OUTPUT: 1920x1080 {ViewPortIn=1280x800, ViewPortOut=1920x1080+0+0}" >/dev/null 2>&1 || true
      else
        xrandr --output "$OUTPUT" --mode 1280x800 >/dev/null 2>&1 || true
      fi

      state_file="''${XDG_RUNTIME_DIR:-/tmp}/tigervnc-picom-was-active"
      if systemctl --user is-active --quiet picom 2>/dev/null; then
        touch "$state_file"
        systemctl --user stop picom 2>/dev/null || true
      else
        rm -f "$state_file"
      fi

      printf 'Resolução ajustada para 1280x800 na saída %s.\n' "$OUTPUT"
    '';
  };

  restoreResolution = pkgs.writeShellApplication {
    name = "x99-res-restore";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      systemd
      xrandr
    ];
    text = ''
      ${xauthLookup}
      export DISPLAY="''${DISPLAY:-:0}"

      OUTPUT="$(xrandr --query 2>/dev/null | awk '/ connected/{print $1; exit}' || true)"
      OUTPUT="''${OUTPUT:-HDMI-0}"

      if command -v nvidia-settings >/dev/null 2>&1; then
        nvidia-settings --assign CurrentMetaMode="$OUTPUT: 1920x1080 {ViewPortIn=1920x1080, ViewPortOut=1920x1080+0+0}" >/dev/null 2>&1 || true
      else
        xrandr --output "$OUTPUT" --preferred >/dev/null 2>&1 || true
      fi

      state_file="''${XDG_RUNTIME_DIR:-/tmp}/tigervnc-picom-was-active"
      if [ -f "$state_file" ]; then
        rm -f "$state_file"
        systemctl --user start picom 2>/dev/null || true
      fi

      printf 'Resolução restaurada para 1920x1080 na saída %s.\n' "$OUTPUT"
    '';
  };

  x0vncserverRunner = pkgs.writeShellApplication {
    name = "x0vncserver-run";
    runtimeInputs = with pkgs; [
      coreutils
      tigervnc
    ];
    text = ''
      ${xauthLookup}
      export DISPLAY="''${DISPLAY:-:0}"

      SECURITY_ARGS=()
      if [ -f "''${XDG_CONFIG_HOME:-$HOME/.config}/tigervnc/passwd" ]; then
        SECURITY_ARGS+=("-PasswordFile" "''${XDG_CONFIG_HOME:-$HOME/.config}/tigervnc/passwd" "-SecurityTypes" "VncAuth,TLSVnc")
      elif [ -f "$HOME/.vnc/passwd" ]; then
        SECURITY_ARGS+=("-PasswordFile" "$HOME/.vnc/passwd" "-SecurityTypes" "VncAuth,TLSVnc")
      else
        SECURITY_ARGS+=("-SecurityTypes" "None")
      fi

      exec x0vncserver \
        -display "$DISPLAY" \
        -rfbport 5900 \
        -AlwaysShared \
        -FrameRate 30 \
        -PollingCycle 30 \
        -CompareFB 1 \
        -MaxProcessorUsage 50 \
        "''${SECURITY_ARGS[@]}"
    '';
  };
in
{
  environment.systemPackages = [
    pkgs.tigervnc
    setX200Resolution
    restoreResolution
  ];

  systemd.user.services.x0vncserver = {
    description = "TigerVNC X0VNCServer (Direct X11 Display Sharing)";
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${x0vncserverRunner}/bin/x0vncserver-run";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };
}
