{ lib, pkgs, ... }:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  rule = mime: use: { inherit mime use; };
in
{
  home.packages =
    with pkgs;
    [
      ouch
      unrar
    ]
    ++ lib.optional isLinux pkgs.sxiv;

  programs.yazi = {
    enable = true;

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
            run = if isLinux then "xdg-open %s1" else "open %s1";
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
        (rule "text/html" [
          "open"
          "editor"
        ])
        (rule "image/*" "image")
        (rule "application/pdf" "open")
        (rule "application/{zip,rar,7z*,tar,gzip,xz,zstd,bzip*,lzma,compress,archive,cpio,arj,xar,ms-cab*}" "extract")
        (rule "text/*" "editor")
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
