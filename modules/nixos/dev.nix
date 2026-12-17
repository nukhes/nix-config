{
  config,
  inputs,
  lib,
  pkgs,
  libPath,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  cfg = config.my.dev or { };

  lsfg-vk = pkgs.callPackage ../../pkgs/lsfg-vk.nix { };
in
{
  imports = [ inputs.artcraft.nixosModules.default ];

  options.my.dev = {
    ollama = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa Ollama (servidor de LLMs locais) com Vulkan.";
    };
    gaming = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa Steam, Gamemode, LSFG-VK e pacotes gráficos 32-bit.";
    };
    artcraft = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa módulos NixOS do ArtCraft (photocraft, vectorcraft, etc.).";
    };
    flatpak = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Ativa Flatpak com remoto Flathub e pacotes selecionados.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.ollama {
      services.ollama = {
        enable = true;
        package = pkgs.ollama-vulkan;
        loadModels = map (m: m.id) (import "${libPath}/ollama-models.nix");
        environmentVariables = {
          OLLAMA_FLASH_ATTENTION = "1";
          OLLAMA_KV_CACHE_TYPE = "q8_0";
          OLLAMA_CONTEXT_LENGTH = "16384";
          OLLAMA_KEEP_ALIVE = "30m";
        };
      };
      systemd.services.ollama.serviceConfig.MemoryDenyWriteExecute = lib.mkForce false;
    })
    (lib.mkIf cfg.gaming {
      environment.systemPackages = [ lsfg-vk ];
      programs = {
        steam = {
          enable = true;
          remotePlay.openFirewall = true;
          dedicatedServer.openFirewall = true;
          localNetworkGameTransfers.openFirewall = true;
        };
        gamemode.enable = true;
      };
      hardware.graphics = {
        enable = true;
        enable32Bit = true;
        extraPackages32 = with pkgs.pkgsi686Linux; [
          gst_all_1.gstreamer
          gst_all_1.gst-plugins-base
          gst_all_1.gst-plugins-good
          gst_all_1.gst-plugins-bad
          gst_all_1.gst-plugins-ugly
          gst_all_1.gst-libav
        ];
      };
      security.pam.loginLimits = [
        {
          domain = "*";
          type = "soft";
          item = "nofile";
          value = "524288";
        }
        {
          domain = "*";
          type = "hard";
          item = "nofile";
          value = "1048576";
        }
      ];
    })
    (lib.mkIf cfg.artcraft {
      programs.artcraft = {
        enable = true;
        apps = [
          "photocraft"
          "vectorcraft_0_4_0"
          "lightcraft"
          "filmcraft"
          "pdfcraft"
        ];
      };
    })
    (lib.mkIf cfg.flatpak {
      services.flatpak = {
        enable = true;
        remotes = [
          {
            name = "flathub";
            location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
          }
        ];
        packages = [
          "com.google.EarthPro"
          "com.usebottles.bottles"
          "dev.vencord.Vesktop"
          "org.ppsspp.PPSSPP"
        ];
        update.auto = {
          enable = true;
          onCalendar = "weekly";
        };
        overrides."com.usebottles.bottles".Context.filesystems = [
          "xdg-data/applications:create"
          "xdg-data/games"
          "~/.config:ro"
        ];
      };
    })
  ];
}
