{ inputs, ... }:
{
  den.aspects.discord.homeManager =
    {
      config,
      lib,
      ...
    }:
    {
      imports = [ inputs.nixcord.homeModules.nixcord ];

      programs.nixcord = {
        enable = true;

        discord = {
          electron.enable = false;
          equicord.enable = false;
          phoenix = {
            enable = true;
            clientMod = "equicord";
          };
        };

        config = {
          plugins = {
            equicordPhoenix = {
              alwaysExpandRoles.enable = true;
              alwaysTrust.enable = true;
              autoZipper.enable = true;
              betterRoleDot.enable = true;
              betterYouTubeEmbeds.enable = true;
              biggerStreamPreview.enable = true;
              bypassPinPrompt.enable = true;
              callTimer.enable = true;
              clearUrls.enable = true;
              copyUserUrls.enable = true;
              crashHandler.enable = true;
              decodeBase64.enable = true;
              expressionManager.enable = true;
              favoriteAnything.enable = true;
              favoriteEmojiFirst.enable = true;
              fixCodeblockGap.enable = true;
              fullSearchContext.enable = true;
              gameActivityToggle.enable = true;
              gifPaste.enable = true;
              gifProviderSwitcher.enable = true;
              homeTyping.enable = true;
              imageLink.enable = true;
              keepCurrentChannel.enable = true;
              markdownTables.enable = true;
              messageLogger = {
                enable = true;
                collapseDeleted = true;
                inlineEdits = false;
              };
              newGuildSettings = {
                enable = true;
                messages = 1;
                showAllChannels = false;
              };
              noF1.enable = true;
              noOnboardingDelay.enable = true;
              noTrack.enable = true;
              openInApp.enable = true;
              platformIndicators = {
                enable = true;
                messages = false;
              };
              readAllNotificationsButton.enable = true;
              sendTimestamps.enable = true;
              settings.enable = true;
              showMeYourName.enable = true;
              silentTyping.enable = true;
              spotifyShareCommands.enable = true;
              typingIndicator.enable = true;
              whoReacted.enable = true;
              whosWatching = {
                enable = true;
                showPanel = true;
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
