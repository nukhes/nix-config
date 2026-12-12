{ lib, pkgs, ... }:

let
  ublockLiteId = "ddkjiahejlhfcafbddmgiahcphecmpfh";
in
{
  programs.google-chrome = {
    enable = true;

    extensions = lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
      { id = ublockLiteId; }
    ];

    commandLineArgs = [
      "--ignore-gpu-blocklist"
      "--enable-unsafe-webgpu"
      "--enable-features=Vulkan"
      "--no-first-run"
      "--no-default-browser-check"
      "--disable-search-engine-choice-screen"
      "--disable-features=OptimizationGuideModelDownloading,OptimizationHintsFetching,OptimizationTargetPrediction,OptimizationHints,Translate,PrivacySandboxSettings4,LensOverlay"
    ];
  };
}
