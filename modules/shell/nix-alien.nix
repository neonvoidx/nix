{ inputs, ... }:
{
  den.aspects.nix-alien = {
    homeManager =
      { pkgs, ... }:
      {
        home.packages = [
          inputs.nix-alien.packages.${pkgs.stdenv.hostPlatform.system}.nix-alien
        ];
      };

    # Required by `nix-alien-ld`, which sets NIX_LD_LIBRARY_PATH itself.
    nixos.programs.nix-ld.enable = true;
  };
}
