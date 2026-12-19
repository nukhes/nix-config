{
  writeShellApplication,
  coreutils,
  curl,
  diffutils,
  git,
  gnused,
  jq,
}:

writeShellApplication {
  name = "suckless-patch";
  runtimeInputs = [
    coreutils
    curl
    diffutils
    git
    gnused
    jq
  ];
  text = builtins.readFile ../bin/scripts/suckless-patch.sh;
}
