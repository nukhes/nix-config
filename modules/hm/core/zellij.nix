_:

{
  programs.zellij = {
    enable = true;
    enableZshIntegration = true;
    attachExistingSession = true;

    settings = {
      mouse_mode = true;
      copy_on_select = true;
      pane_frames = false;
      show_startup_tips = false;
    };
  };
}
