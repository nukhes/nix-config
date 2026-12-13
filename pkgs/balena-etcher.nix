{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  nspr,
  nss,
  glib,
  gtk3,
  atk,
  cairo,
  pango,
  alsa-lib,
  libdrm,
  mesa,
  cups,
  systemd,
  libuuid,
  at-spi2-core,
  libxshmfence,
  libx11,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  libxrender,
  libxcb,
  libxscrnsaver,
  libxtst,
  libGL,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "balena-etcher";
  version = "1.18.11";

  src = fetchurl {
    url = "https://github.com/balena-io/etcher/releases/download/v${finalAttrs.version}/balena-etcher_${finalAttrs.version}_amd64.deb";
    sha256 = "0bhpijhwi9dpx1fwx3d564agfgxa485d9j97hkk6fgb8svm3h249";
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    nspr
    nss
    glib
    gtk3
    atk
    cairo
    pango
    alsa-lib
    libdrm
    mesa
    cups
    systemd
    libuuid
    at-spi2-core
    libxshmfence
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libxrender
    libxcb
    libxscrnsaver
    libxtst
  ];

  unpackPhase = ''dpkg -x "$src" .'';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/opt"
    cp -r opt/balenaEtcher "$out/opt/"
    cp -r usr/share "$out/share"

    substituteInPlace "$out/share/applications/balena-etcher.desktop" \
      --replace-fail "/opt/balenaEtcher/balena-etcher" "$out/bin/balena-etcher"

    makeWrapper "$out/opt/balenaEtcher/balena-etcher" "$out/bin/balena-etcher" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ libGL ]}" \
      --add-flags "--no-sandbox"
    runHook postInstall
  '';

  meta = {
    description = "Flash OS images to SD cards and USB drives";
    homepage = "https://etcher.balena.io/";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "balena-etcher";
  };
})
