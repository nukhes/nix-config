{
  config,
  pkgs,
  ...
}:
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
            # Caps Lock: toque = Esc | segurar = Ctrl
            capslock = "overload(control, esc)";

            # Home Row Mods (toque = letra | segurar = modificador)
            a = "lettermod(meta, a, 150, 200)";
            s = "lettermod(alt, s, 150, 200)";
            d = "lettermod(shift, d, 150, 200)";
            f = "lettermod(control, f, 150, 200)";

            j = "lettermod(control, j, 150, 200)";
            k = "lettermod(shift, k, 150, 200)";
            l = "lettermod(alt, l, 150, 200)";
            ";" = "lettermod(meta, ;, 150, 200)";

            # Barra de Espaço: toque = espaço | segurar = camada [nav]
            space = "overload(nav, space)";
          };

          # Camada de navegação e acentos rápidos (segurando Espaço)
          nav = {
            h = "left";
            j = "down";
            k = "up";
            l = "right";
            u = "pageup";
            d = "pagedown";
            "0" = "home";
            "4" = "end";

            # Dead keys para acentuação PT-BR sem esticar os dedos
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
