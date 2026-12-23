{ inputs, ... }:
{
  den.aspects.wow.homeManager =
    { pkgs, ... }:
    {
      imports = [ inputs.curseforge.homeManagerModules.default ];

      programs.curseforge.enable = true;

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/curseforge" = "curseforge.desktop";
        };
      };
    };
}
