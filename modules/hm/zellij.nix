_:

{
  hm.modules.common = _: {
    programs.zellij = {
      enable = true;

      enableZshIntegration = true;
      attachExistingSession = true;
      exitShellOnExit = false;

      settings = {
        mouse_mode = true;
        copy_on_select = true;
        pane_frames = false;
        show_startup_tips = false;
      };
    };
  };
}
