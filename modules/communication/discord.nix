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
                  bigger-stream-preview.enable = true;
                  call-timer.enable = true;
                  clear-urls.enable = true;
                  desktop-themes = {
                    enable = true;
                    theme = "file:stylix.theme.css";
                  };
                  # TODO when nitro runs out
                  fakenitro.enable = false;
                  fix-embeds.enable = true;
                  fonts.enable = true;
                  game-activity-toggle.enable = true;
                  gif-paste.enable = true;
                  gif-provider-switcher = {
                    enable = true;
                    provider = "tenor";
                  };
                  hide-composer-buttons.enable = true;
                  message-logger.enable = true;
                  no-f1.enable = true;
                  no-telemetry.enable = true;
                  read-all.enable = true;
                  silent-typing.enable = true;
                };
                # Phoenix has no Vencord theming; Sunbird's Mana engine
                # applies the same Stylix palette from a .theme.css file.
                themes.stylix = pkgs.writeText "stylix.theme.css" (
                  config.stylix.targets.nixcord.themeBody
                  + ''

                    /* Discord updated presence colors; keep them mapped to Stylix. */
                    :root,
                    .theme-dark,
                    .theme-darker,
                    .theme-midnight,
                    .visual-refresh {
                      --green-300: var(--base0B) !important;
                      --green-400: var(--base0B) !important;
                      --green-430: var(--base0B) !important;
                      --green-500: var(--base0B) !important;
                      --status-online: var(--base0B) !important;
                    }

                    rect[fill="#43a25a"],
                    path[fill="#43a25a"],
                    svg[fill="#43a25a"],
                    rect[fill="#3ba55c"],
                    path[fill="#3ba55c"],
                    svg[fill="#3ba55c"],
                    rect[fill="#40a258"],
                    path[fill="#40a258"],
                    svg[fill="#40a258"] {
                      fill: var(--status-positive) !important;
                    }
                  ''
                );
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
