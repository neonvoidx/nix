{ inputs, ... }:
{
  den.aspects.discord.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      c = config.lib.stylix.colors.withHashtag;

      # Sunbird's theme engine only applies colours. Phoenix exposes fonts
      # separately, so mirror the Stylix families in a tiny plugin.
      sunbirdFonts = pkgs.writeText "sunbird-fonts.js" ''
        // @description Applies the Stylix Sans and Mono fonts to Discord
        // @version 1.0.0
        // @author neonvoid
        // @platform desktop

        if (phoenix.fonts) {
          phoenix.fonts.set({
            main: "${config.stylix.fonts.sansSerif.name}",
            mono: "${config.stylix.fonts.monospace.name}",
          });
        }
      '';
    in
    {
      imports = [ inputs.nixcord.homeModules.nixcord ];

      programs.nixcord = {
        enable = true;

        discord = {
          electron.enable = false;
          equicord.enable = false;
          phoenix = {
            enable = true;
            clientMod = "sunbird";
            sunbird = {
              config = {
                plugins = {
                  always-expand-roles.enable = true;
                  anonymise-file-names.enable = false;
                  bigger-stream-preview.enable = true;
                  call-timer.enable = true;
                  clear-urls.enable = true;
                  desktop-themes = {
                    enable = true;
                    theme = "file:stylix.theme.css";
                  };
                  emoji-spam = {
                    enable = true;
                    words = "OK, YES, NO, GAY,HA GAY";
                  };
                  # TODO when nitro runs out
                  fakenitro.enable = false;
                  favorite-anything.enable = true;
                  fix-embeds.enable = true;
                  fonts.enable = true;
                  game-activity-toggle.enable = true;
                  gif-paste.enable = true;
                  gif-provider-switcher = {
                    enable = true;
                    provider = "tenor";
                  };
                  hide-composer-buttons = {
                    enable = true;
                    voice = true;
                  };
                  message-logger = {
                    enable = true;
                    keepAcrossRestarts = true;
                  };
                  new-guild-settings = {
                    enable = true;
                    hideMutedChannels = true;
                    messages = "1";
                  };
                  no-f1.enable = true;
                  no-telemetry.enable = true;
                  platform-indicators = {
                    enable = true;
                    messageHeaders = false;
                    showSelf = false;
                  };
                  quick-delete.enable = true;
                  read-all.enable = true;
                  reverse-image-search.enable = true;
                  send-timestamps.enable = true;
                  scroll-speed-fix.enable = true;
                  show-me-your-name.enable = true;
                  silent-typing.enable = true;
                };
                themes.stylix = pkgs.writeText "stylix.theme.css" /* css */ ''
                  :root {
                    --bg-tertiary: ${c.base00};
                    --bg-secondary: ${c.base01};
                    --bg-primary: ${c.base00};
                    --bg-elevated: ${c.base02};
                    --accent-color: ${c.base0D};
                    --text-normal: ${c.base05};
                    --text-muted: ${c.base04};
                    --ui-border-color: ${c.base02};
                    --radius-scale: 1;

                    --status-positive-background: ${c.base0B};
                    --status-positive-text: ${c.base0B};
                    --status-positive: ${c.base0B};
                    --status-success: ${c.base0B};
                    --status-online: ${c.base0B};
                    --status-warning-background: ${c.base09};
                    --status-warning: ${c.base09};
                    --status-danger-background: ${c.base08};
                    --status-danger: ${c.base08};
                  }
                '';
              };
              userPlugins = {
                fonts = sunbirdFonts;
              };
            };
          };
        };
      };

      # Create systemd service for discord with proper ordering
      systemd.user.services.discord = {
        Unit = {
          Description = "Discord Client";
          After = [
            "graphical-session.target"
          ];
          PartOf = [ "umbriel-session.target" ];
        };
        Service = {
          ExecStart = lib.getExe config.programs.nixcord.finalPackage.phoenix;
          Environment = [
            "NIXOS_OZONE_WL=1"
            "ELECTRON_OZONE_PLATFORM_HINT=wayland"
          ];
          Restart = "on-failure";
          RestartSec = 3;
        };
        Install = {
          WantedBy = [ "umbriel-session.target" ];
        };
      };
    };
}
