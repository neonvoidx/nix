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
          enable = false;
          equicord.enable = true;
          openASAR.enable = true;
          krisp.enable = true;
          settings = {
            enableHardwareAcceleration = false;
            openasar.quickstart = true;
            openasar.setup = true;
          };

          phoenix = {
            enable = true;
            sunbird = {
              enable = true;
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

        config = {
          plugins = {
            alwaysExpandRoles.enable = true;
            alwaysTrust.enable = true;
            autoZipper.enable = true;
            betterRoleDot.enable = true;
            betterYouTubeEmbeds.enable = true;
            bypassPinPrompt.enable = true;
            clearUrls.enable = true;
            copyUserUrls.enable = true;
            crashHandler.enable = true;
            decodeBase64.enable = true;
            disableDeepLinks.enable = true;
            expressionManager.enable = true;
            # fakeNitro = {
            #   enable=true;
            #   disableEmbedPermissionCheck=true;
            # };
            favoriteEmojiFirst.enable = true;
            fixCodeblockGap.enable = true;
            fullSearchContext.enable = true;
            gameActivityToggle.enable = true;
            gifPaste.enable = true;
            homeTyping.enable = true;
            imageLink.enable = true;
            keepCurrentChannel.enable = true;
            markdownTables.enable = true;
            messageLogger = {
              enable = true;
              collapseDeleted = true;
              inlineEdits = false;
            };
            noOnboardingDelay.enable = true;
            noTrack.enable = true;
            openInApp.enable = true;
            readAllNotificationsButton.enable = true;
            settings.enable = true;
            silentTyping.enable = true;
            spotifyShareCommands.enable = true;
            supportHelper.enable = true;
            gifProviderSwitcher = {
              enable = true;
              provider = [ "tenor" ];
            };
            typingIndicator.enable = true;
            webContextMenus.enable = true;
            webKeybinds.enable = true;
            webScreenShareFixes.enable = true;
            whoReacted.enable = true;
            whosWatching = {
              enable = true;
              showPanel = true;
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
          PartOf = [
            "umbriel-session.target"
            "hyprland-session.target"
          ];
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
          WantedBy = [
            "umbriel-session.target"
            "hyprland-session.target"
          ];
        };
      };
    };
}
