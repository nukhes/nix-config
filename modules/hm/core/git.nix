{ config, ... }:

let
  inherit (config.my) user;
  nixConfigDir = "${config.home.homeDirectory}/${user.configDirName}";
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
        user.name = user.fullName;
        user.email = user.gitEmail;
        init.defaultBranch = "main";
        pull.rebase = false;
        rebase.autoStash = true;
        gpg.format = "ssh";
        user.signingkey = "~/.ssh/id_ed25519.pub";
        commit.gpgsign = true;
      };
      includes = [
        {
          condition = "gitdir:${nixConfigDir}/";
          contents.core.hooksPath = ".githooks";
        }
      ];
      extraConfig = {
        credential = {
          helper = "${pkgs.git-credential-manager}/bin/git-credential-manager";
          credentialStore = "secretservice";
        };
      };
    };

    gh.enable = true;
  };
}
