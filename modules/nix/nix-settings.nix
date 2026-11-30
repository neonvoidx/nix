{ inputs, ... }:
{
  den.aspects.nix-settings.nixos =
    {
      lib,
      pkgs,
      ...
    }:
    let
      caches = import ../../assets/nix/caches.nix;
    in
    {
      nixpkgs = {
        config = {
          allowUnfree = true;
          permittedInsecurePackages = [
          ];
        };
      };
      nix = {
        gc = {
          automatic = lib.mkDefault true;
          dates = lib.mkDefault "daily";
          options = lib.mkDefault "--delete-older-than 5d";
        };
        settings = {
          nix-path = [ "nixpkgs=${inputs.nixpkgs}" ];
          # Push realised local builds into the personal Cachix cache.
          # The hook runs as root in the Nix daemon environment, so it has to
          # load the SOPS-decrypted token itself rather than inherit a shell
          # variable. Keep the secret out of the store by reading it at runtime.
          post-build-hook = pkgs.writeShellScript "push-to-neonvoidx-cachix" ''
            set -eu

            if [ -z "$OUT_PATHS" ] || [ ! -r /run/secrets/cachix ]; then
              exit 0
            fi

            CACHIX_AUTH_TOKEN="$(< /run/secrets/cachix)"
            export CACHIX_AUTH_TOKEN

            for path in $OUT_PATHS; do
              # A failing post-build hook aborts Nix's build loop; cache
              # uploads must never break a local build or system switch.
              if ! ${pkgs.cachix}/bin/cachix push neonvoidx "$path"; then
                echo "warning: cachix push failed for $path" >&2
              fi
            done
          '';
          # enable flakes
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          accept-flake-config = true;
          auto-optimise-store = true;
          inherit (caches) substituters trusted-public-keys;
          trusted-substituters = caches.substituters;
          trusted-users = [
            "root"
            "@wheel"
          ];
          allowed-users = [
            "root"
            "@wheel"
          ];
          connect-timeout = 10;
          stalled-download-timeout = 100;
          download-attempts = 5;
        };
      };

      # Log rebuild
      system.activationScripts.logRebuildTime = {
        text = ''
          LOG_FILE="/var/log/nixos-rebuild-log.json"
          TIMESTAMP=$(date "+%d/%m")
          GENERATION=$(readlink /nix/var/nix/profiles/system | grep -o '[0-9]\+')

          echo "{\"last_rebuild\": \"$TIMESTAMP\", \"generation\": $GENERATION}" > "$LOG_FILE"
          chmod 644 "$LOG_FILE"
        '';
      };
    };
}
