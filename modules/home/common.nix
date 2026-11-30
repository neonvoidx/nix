{
  den.aspects.common.homeManager =
    {
      pkgs,
      lib,
      ...
    }:
    {
      home = {
        activation.cleanupLegacyKvantumBase16 = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
          target="$HOME/.config/Kvantum/Base16Kvantum"
          if [ -L "$target" ] && [ ! -d "$target" ]; then
            rm -f "$target"
          fi
        '';

        # The NixOS-integrated HM module does not install the standalone CLI.
        packages = [ pkgs.home-manager ];
        sessionVariables = {
          EDITOR = "nvim";
          VISUAL = "nvim";
          BROWSER = "firefox";
          TERMINAL = "kitty";
          SSH_ASKPASS_REQUIRE = "never";
        };
      };

      programs = {
        ssh = {
          enable = true;
          enableDefaultConfig = false;
          settings = {
            "*" = {
              AddKeysToAgent = "yes";
            };
            "dockerbox" = {
              HostName = "192.168.86.4";
              User = "neonvoid";
              IdentityFile = "~/.ssh/id_ed25519";
            };
          };
        };

        # Enable bash just for shell scripts and stuff, even though we use ZSH
        bash.enable = true;
        home-manager.enable = true;
      };

      services = {
        ssh-agent.enable = true;
        playerctld.enable = true;
      };
    };
}
