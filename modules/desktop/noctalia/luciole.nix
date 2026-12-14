{ ... }:
{
  den.aspects.luciole = {
    nixos =
      { pkgs, ... }:
      {
        services.gvfs.enable = true;
        xdg.portal = {
          extraPortals = [ pkgs.luciole ];
          config = {
            common."org.freedesktop.impl.portal.FileChooser" = [
              "luciole"
              "gtk"
            ];
            umbriel."org.freedesktop.impl.portal.FileChooser" = [
              "luciole"
              "gtk"
            ];
          };
        };
      };

    homeManager =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.luciole ];
        xdg.configFile."luciole/config.toml".text = /* toml */ ''
          [browser]
          background_opacity = 0.8
          grid_icon_size = 256
          show_hidden = true
          show_size_caption = true
          typing_mode = "typeahead"
          view_mode = "grid"
        '';
      };
  };
}
