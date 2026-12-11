{ config, ... }:

{
  xdg.enable = true;

  home = {
    preferXdgDirectories = true;

    sessionVariables = {
      LESSHISTFILE = "-";
      CARGO_HOME = "${config.xdg.dataHome}/cargo";
      GOPATH = "${config.xdg.dataHome}/go";
      RUSTUP_HOME = "${config.xdg.dataHome}/rustup";
      NPM_CONFIG_CACHE = "${config.xdg.cacheHome}/npm";
      NPM_CONFIG_USERCONFIG = "${config.xdg.configHome}/npm/npmrc";
      ANDROID_USER_HOME = "${config.xdg.dataHome}/android";
      WGETRC = "${config.xdg.configHome}/wgetrc";
      PYTHON_HISTORY = "${config.xdg.stateHome}/python_history";
      NODE_REPL_HISTORY = "${config.xdg.stateHome}/node_repl_history";
      SQLITE_HISTORY = "${config.xdg.stateHome}/sqlite_history";
      DOCKER_CONFIG = "${config.xdg.configHome}/docker";
      ELECTRUMDIR = "${config.xdg.dataHome}/electrum";
      CONTINUE_GLOBAL_DIR = "${config.xdg.configHome}/continue";
      COPILOT_HOME = "${config.xdg.configHome}/copilot";
    };
  };
}
