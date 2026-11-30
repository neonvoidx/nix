{ inputs, ... }:
{
  den.aspects.discord.homeManager =
    { config, ... }:
    {
      imports = [ inputs.nixcord.homeModules.nixcord ];

      programs.nixcord = {
        enable = true;

        discord = {
          equicord.enable = true;
          openASAR.enable = true;
          krisp.enable = true;
          settings = {
            enableHardwareAcceleration = false;
            openasar.quickstart = true;
            openasar.setup = true;
          };
        };

        config = {
          plugins = {
            alwaysExpandRoles.enable = true;
            alwaysTrust.enable = true;
            # autoJumpToMessage.enable = true;
            anonymiseFileNames = {
              enable = true;
              method = 2;
            };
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
            questify = {
              enable = true;
              disableAccountPanelPromo = true;
              disableFriendsListPromo = true;
              disableMembersListPromo = true;
              disableQuestsEverything = true;
              disableRelocationNotices = true;
            };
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
          ExecStart = "${config.programs.nixcord.finalPackage.discord}/bin/discord";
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
