{
  config,
  lib,
  osConfig ? null,
  ...
}:

let
  hasNvidia =
    osConfig != null && builtins.elem "nvidia" (osConfig.services.xserver.videoDrivers or [ ]);
in
{
  services.picom = {
    enable = true;
    backend = "glx";
    vSync = true;

    shadow = true;
    shadowOpacity = 0.45;

    fade = true;
    fadeDelta = 5;
    fadeSteps = [
      0.03
      0.03
    ];

    settings = {
      shadow-radius = 24;
      shadow-offset-x = -22;
      shadow-offset-y = -22;
      shadow-exclude = [
        "window_type = 'menu'"
        "window_type = 'dropdown_menu'"
        "window_type = 'popup_menu'"
        "window_type = 'tooltip'"
        "window_type = 'dnd'"
        "class_g = 'dwm'"
        "class_g = 'dmenu'"
        "_GTK_FRAME_EXTENTS@"
      ];

      corner-radius = 12;
      rounded-corners-exclude = [
        "window_type = 'dock'"
        "window_type = 'desktop'"
        "class_g = 'dwm'"
        "class_g = 'dmenu'"
      ];

      detect-client-opacity = true;
      detect-transient = true;
      detect-client-leader = true;
      mark-wmwin-focused = true;
      mark-ovredir-focused = true;

      use-damage = true;
      unredir-if-possible = true;
      xrender-sync-fence = hasNvidia;
    };
  };

  systemd.user.services.picom = lib.mkIf config.services.picom.enable {
    Unit = {
      StartLimitIntervalSec = 30;
      StartLimitBurst = 3;
    };
    Service.Restart = lib.mkForce "on-failure";
  };
}
