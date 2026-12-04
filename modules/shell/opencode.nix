{ lib, ... }:
{
  den.aspects.opencode.homeManager = {
    programs = {
      # NOTE: Input/Output token costs
      # https://opencode.ai/docs/zen#pricing
      opencode = {
        enable = true;

        # The pinned stylix target still writes programs.opencode.tui.theme,
        # which OpenCode 2 ignores and Home Manager warns about. Clear the whole
        # attrset at higher precedence while keeping stylix's generated theme.
        tui = lib.mkOverride 50 { };

        enableMcpIntegration = true;

        commands = ../../assets/ai/commands;

        settings = {
          default_agent = "build";
          mcp = {
            timeout = {
              startup = 45000;
            };

            # Home Manager's programs.mcp integration drops free-form server
            # fields, so pin the protocol here. OpenCode's "auto" probe fails
            # against mcp-nixos, which serves the 2026-07-28 revision.
            servers.mcp-nixos = {
              type = "local";
              command = [
                "nix"
                "run"
                "github:utensils/mcp-nixos"
                "--"
              ];
              protocol = "2026-07-28";
            };
          };

          # OpenCode 2 uses ordered permission rules (last match wins).
          permissions = [
            {
              action = "external_directory";
              resource = "*";
              effect = "ask";
            }
          ]
          ++
            map
              (command: {
                action = "shell";
                resource = command;
                effect = "ask";
              })
              [
                "git commit*"
                "git pull*"
                "git merge*"
                "git push*"
                "git reset*"
                "git clean*"
                "git branch -D*"
                "git checkout --*"
                "git restore*"
                "git rebase*"
              ];

          model = "opencode/big-pickle";
          enabled_providers = [ "opencode" ];
          tools.websearch = true;
          small_model = "opencode/big-pickle";
          share = "disabled";
        };

        cli = {
          theme = {
            name = "stylix";
          };
          scroll = {
            speed = 3;
            acceleration = true;
          };
          diffs = {
            view = "auto";
            wrap = "word";
          };
          session = {
            sidebar = "auto";
            scrollbar = false;
            thinking = "hide";
          };
          animations = true;
        };
      };

      zsh.initContent = "alias oc=opencode";
    };
  };
}
