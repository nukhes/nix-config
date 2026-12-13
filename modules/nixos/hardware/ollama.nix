{
  lib,
  pkgs,
  libPath,
  ...
}:

{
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

  # Required for Vulkan/ggml shader JIT compilation.
  systemd.services.ollama.serviceConfig.MemoryDenyWriteExecute = lib.mkForce false;
}
