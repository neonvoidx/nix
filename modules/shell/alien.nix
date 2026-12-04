{
  den.aspects.nix-alien.nixos = { pkgs, ... }: {
    programs.nix-ld = {
      enable = true;
    };
    environment.systemPackages = with pkgs; [
      nix-alien
    ];
  };

}
