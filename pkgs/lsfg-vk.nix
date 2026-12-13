{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  qt6,
  vulkan-loader,
  libGL,
  gnused,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "lsfg-vk";
  version = "1.0.0";

  src = fetchurl {
    url = "https://github.com/PancakeTAS/lsfg-vk/releases/download/v${finalAttrs.version}/lsfg-vk-${finalAttrs.version}.x86_64.tar.zst";
    hash = "sha256-fjHW852icfvFCuihsJLLh0vGZkdl1bc1nTiXAFf1/P8=";
  };

  dllSrc = fetchurl {
    url = "https://files.catbox.moe/ppy9g5.dll";
    hash = "sha256-2L3jnkj36hKtPnCTVNPDIdPkcOpNthfj/GS/C+yzzUM=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    qt6.qtbase
    qt6.qtdeclarative
    vulkan-loader
    libGL
  ];

  # Upstream release archive is gzip-compressed despite its .tar.zst filename.
  unpackPhase = ''tar -xzf "$src"'';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/lossless"
    cp -r usr/* "$out/" 2>/dev/null || cp -r bin lib share "$out/"
    cp "${finalAttrs.dllSrc}" "$out/lib/lossless/Lossless.dll"

    substituteInPlace "$out/share/vulkan/implicit_layer.d/VkLayer_LS_frame_generation.json" \
      --replace-fail '"library_path": "liblsfg-vk.so"' "\"library_path\": \"$out/lib/liblsfg-vk.so\""

    substituteInPlace "$out/share/applications/lsfg-vk-ui.desktop" \
      --replace-fail 'Exec=lsfg-vk-ui' "Exec=$out/bin/lsfg-vk-ui" \
      --replace-fail 'Icon=gay.pancake.lsfg-vk-ui' "Icon=$out/share/icons/hicolor/256x256/apps/gay.pancake.lsfg-vk-ui.png"
    runHook postInstall
  '';

  postFixup = ''
    mv "$out/bin/lsfg-vk-ui" "$out/bin/.lsfg-vk-ui-qt"
    cat > "$out/bin/lsfg-vk-ui" <<EOF
    #!${stdenv.shell}
    set -eu
    cfg_dir="\''${XDG_CONFIG_HOME:-\$HOME/.config}/lsfg-vk"
    cfg="\$cfg_dir/conf.toml"
    dll="$out/lib/lossless/Lossless.dll"
    mkdir -p "\$cfg_dir"
    if [ ! -f "\$cfg" ]; then
      cat > "\$cfg" <<CONF
    version = 1

    [global]
    dll = "\$dll"

    [[game]]
    exe = "games"
    multiplier = 3
    flow_scale = 1.0
    performance_mode = true
    hdr_mode = false
    experimental_present_mode = "fifo"
    CONF
    else
      ${gnused}/bin/sed -i "s|^dll = \"/nix/store/.*\"|dll = \"\$dll\"|" "\$cfg"
    fi
    exec "$out/bin/.lsfg-vk-ui-qt" "\$@"
    EOF
    chmod +x "$out/bin/lsfg-vk-ui"
  '';

  meta = {
    description = "Lossless Scaling Frame Generation for Vulkan";
    homepage = "https://github.com/PancakeTAS/lsfg-vk";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "lsfg-vk-ui";
  };
})
