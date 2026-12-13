{
  config,
  lib,
  osConfig ? null,
  ...
}:

let
  home = config.home.homeDirectory;
  gen = mimes: app: lib.genAttrs mimes (_: [ "${app}.desktop" ]);
  hasNvidia =
    osConfig != null && builtins.elem "nvidia" (osConfig.services.xserver.videoDrivers or [ ]);

  archiveMimes = [
    "multipart/x-zip"
  ]
  ++ map (t: "application/${t}") (
    lib.concatMap
      (t: [
        "x-${t}"
        "x-${t}-compressed-tar"
      ])
      [
        "bzip"
        "bzip2"
        "bzip3"
        "xz"
        "lzma"
        "lz4"
        "lzip"
        "lrzip"
        "rzip"
      ]
    ++ [
      "zip"
      "x-zip"
      "x-zip-compressed"
      "x-7z-compressed"
      "x-7z-compressed-tar"
      "x-rar"
      "x-rar-compressed"
      "vnd.rar"
      "x-tar"
      "x-compressed-tar"
      "x-gtar"
      "x-tarz"
      "gzip"
      "x-gzip"
      "zstd"
      "x-zstd-compressed-tar"
      "x-lzop"
      "x-tzo"
      "x-compress"
      "x-archive"
      "x-ar"
      "x-arj"
      "x-lha"
      "x-lhz"
      "x-cpio"
      "x-cpio-compressed"
      "x-deb"
      "vnd.debian.binary-package"
      "x-rpm"
      "x-source-rpm"
      "vnd.ms-cab-compressed"
      "x-cd-image"
      "x-iso9660-image"
      "x-java-archive"
      "java-archive"
      "x-jar"
      "x-zoo"
      "x-zpaq"
      "vnd.squashfs"
    ]
  );
in
{
  home.sessionVariables = {
    ICEAUTHORITY = "${config.xdg.cacheHome}/ICEauthority";
    WINEPREFIX = "${config.xdg.dataHome}/wine";
    XCOMPOSECACHE = "${config.xdg.cacheHome}/X11/xcompose";
  }
  // lib.optionalAttrs hasNvidia {
    CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
    __GL_SHADER_DISK_CACHE_PATH = "${config.xdg.cacheHome}/nv";
  };

  stylix.targets = {
    xresources.enable = true;
    feh.enable = false;
    firefox.profileNames = [ "default-profile" ];
    gtk.flatpakSupport.enable = false;
  };

  xresources.path = "${config.xdg.configHome}/X11/Xresources";

  xdg = {
    userDirs = {
      enable = true;
      createDirectories = true;
      download = "${home}/tmp";
      desktop = home;
      documents = "${home}/var";
      music = home;
      pictures = home;
      projects = "${home}/src";
      publicShare = home;
      templates = home;
      videos = home;
      extraConfig.DEVELOPMENT = "${home}/src";
    };

    mimeApps = {
      enable = true;
      defaultApplications =
        gen [ "inode/directory" ] "thunar"
        // gen [
          "application/pdf"
          "application/epub+zip"
          "application/x-cbz"
          "application/postscript"
        ] "org.pwmt.zathura"
        // gen [
          "text/plain"
          "text/markdown"
          "text/x-cmake"
          "application/json"
          "application/javascript"
          "application/xml"
        ] "nvim"
        // gen [
          "image/png"
          "image/jpeg"
          "image/gif"
          "image/webp"
          "image/bmp"
        ] "sxiv"
        // gen [
          "text/html"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
          "x-scheme-handler/about"
          "x-scheme-handler/unknown"
        ] "firefox"
        // gen archiveMimes "xarchiver";
      associations.added."text/html" = [ "nvim.desktop" ];
    };
  };
}
