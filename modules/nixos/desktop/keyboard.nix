{ lib, ... }:

let
  homeRowMods = lib.mapAttrs (k: m: "lettermod(${m}, ${k}, 150, 200)") {
    a = "meta";
    s = "alt";
    d = "shift";
    f = "control";
    j = "control";
    k = "shift";
    l = "alt";
    ";" = "meta";
  };
in
{
  console.useXkbConfig = true;

  services = {
    xserver = {
      autoRepeatDelay = 200;
      autoRepeatInterval = 35;
      xkb = {
        layout = "us";
        variant = "intl";
      };
    };

    keyd = {
      enable = true;
      keyboards.default = {
        ids = [ "*" ];
        settings = {
          main = {
            capslock = "overload(control, esc)";
            space = "overload(nav, space)";
          }
          // homeRowMods;

          nav = {
            h = "left";
            j = "down";
            k = "up";
            l = "right";
            u = "pageup";
            d = "pagedown";
            "0" = "home";
            "4" = "end";
            q = "'";
            w = "~";
            e = "^";
            r = "`";
          };
        };
      };
    };
  };
}
