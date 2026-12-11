{ lib, pkgs, ... }:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  openCmd = if isLinux then "xdg-open %s1" else "open %s1";
in
{
  home.packages =
    with pkgs;
    [
      ouch
      unrar
    ]
    ++ lib.optionals isLinux [ sxiv ];

  programs.yazi = {
    enable = true;
    enableZshIntegration = true;

    settings = {
      mgr = {
        show_hidden = true;
        sort_by = "alphabetical";
        sort_sensitive = false;
        sort_reverse = false;
        sort_dir_first = true;
      };

      opener = {
        open = [
          {
            run = openCmd;
            orphan = true;
            desc = "Open";
          }
        ];
        image = [
          {
            run = if isLinux then "sxiv -a %s" else "open %s";
            orphan = true;
            desc = if isLinux then "sxiv" else "Open";
          }
        ];
        extract = [
          {
            run = "ouch decompress --yes %s";
            desc = "Extract here with ouch";
          }
        ];
        editor = [
          {
            run = "\${EDITOR:-nvim} %s";
            block = true;
            desc = "$EDITOR";
          }
        ];
      };

      open.prepend_rules = [
        {
          mime = "text/html";
          use = [
            "open"
            "editor"
          ];
        }
        {
          mime = "image/*";
          use = "image";
        }
        {
          mime = "application/pdf";
          use = "open";
        }
        {
          mime = "application/{zip,rar,7z*,tar,gzip,xz,zstd,bzip*,lzma,compress,archive,cpio,arj,xar,ms-cab*}";
          use = "extract";
        }
        {
          mime = "text/*";
          use = "editor";
        }
      ];
    };

    keymap.mgr.prepend_keymap = [
      {
        on = [ "E" ];
        run = "shell -- ouch decompress --yes %s";
        desc = "Extract archive with ouch";
      }
    ];
  };
}
