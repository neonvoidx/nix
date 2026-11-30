{ inputs, ... }:
{
  den.aspects.luciole = {
    nixos =
      { pkgs, ... }:
      {
        services.gvfs.enable = true;
        xdg.portal = {
          extraPortals = [ inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default ];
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
      { ... }:
      {
        imports = [ inputs.luciole.homeModules.default ];
        programs.luciole = {
          enable = true;
          settings.browser = {
            background_opacity = 0.8;
            grid_icon_size = 256;
            show_hidden = true;
            show_size_caption = true;
            typing_mode = "typeahead";
            view_mode = "grid";
          };
        };
        # Luciole's colors.toml is rendered at runtime by Noctalia's
        # built-in "luciole" theme template (see noctalia.nix).
      };
  };
}
