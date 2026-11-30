{
  den.aspects.btop.homeManager = {
    programs.btop = {
      enable = true;
    };
    programs.zsh.shellAliases = {
      top = "btop";
      htop = "btop";
    };
  };
}
