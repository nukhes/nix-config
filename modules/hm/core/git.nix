{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.my) user;
in
{
  home.shellAliases = {
    gs = "git status";
    gss = "git status -s";
    ga = "git add";
    gaa = "git add --all";
    gc = "git commit";
    gcm = "git commit -m";
    gca = "git commit --amend";
    gp = "git push";
    gpl = "git pull";
    gpo = "git push origin HEAD";
    gl = "git log --oneline --graph --decorate --all";
    gd = "git diff";
    gds = "git diff --staged";
    gb = "git branch";
    gba = "git branch -a";
    gco = "git checkout";
    gcb = "git checkout -b";
    gcp = "git cherry-pick";
    gr = "git restore";
  };

  programs = {
    git = {
      enable = true;
      lfs.enable = true;
      settings = {
        user = {
          name = user.fullName;
          email = user.gitEmail;
          signingkey = "~/.ssh/id_ed25519.pub";
        };
        init.defaultBranch = "main";
        pull.rebase = false;
        rebase.autoStash = true;
        gpg.format = "ssh";
        commit.gpgsign = true;
        credential = {
          helper = lib.getExe pkgs.git-credential-manager;
          credentialStore = if pkgs.stdenv.hostPlatform.isDarwin then "keychain" else "secretservice";
        };
      };
      includes = [
        {
          condition = "gitdir:${config.home.sessionVariables.NIX_CONFIG_DIR}/";
          contents.core.hooksPath = ".githooks";
        }
      ];
    };

    gh.enable = true;
  };
}
