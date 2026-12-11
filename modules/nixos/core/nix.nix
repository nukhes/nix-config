{
  config,
  lib,
  ...
}:

let
  githubTokenSecret = ../../../secrets/github/nukhes/nix-access-tokens.age;
  hasGithubTokenSecret = builtins.pathExists githubTokenSecret;
in
{
  age.secrets.nix-access-tokens = lib.mkIf hasGithubTokenSecret {
    file = githubTokenSecret;
    owner = "root";
    group = config.my.user.group;
    mode = "0440";
  };

  nix = {
    extraOptions = lib.mkIf hasGithubTokenSecret ''
      !include ${config.age.secrets.nix-access-tokens.path}
    '';

    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };
}
