{ inputs, ... }:
{
  den.aspects.deadlock.homeManager =
    { pkgs, ... }:
    {
      home.packages = [
        inputs.shiv.packages.${pkgs.stdenv.hostPlatform.system}.default
      ];
    };
}
