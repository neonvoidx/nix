{ inputs, ... }:
{
  den.aspects.wow.homeManager =
    { pkgs, ... }:
    let
      tradeskillmaster = {
        pname = "tradeskillmaster";
        version = "1.0.17";
        src = pkgs.fetchurl {
          url = "https://tsm-desktop-app-builds-production.nyc3.cdn.digitaloceanspaces.com/versions/1.0.17/TradeSkillMaster.AppImage";
          hash = "sha256-TRGQfn4uoU4DoUDnBDYh3P/CuETVwHDC2vlBRyxnw9Q=";
        };
      };
    in
    {
      imports = [ inputs.curseforge.homeManagerModules.default ];

      programs.curseforge.enable = true;

      home.packages = [
        (pkgs.appimageTools.wrapType2 {
          inherit (tradeskillmaster) pname version src;

          extraInstallCommands =
            let
              contents = pkgs.appimageTools.extract {
                inherit (tradeskillmaster) pname version src;
              };
            in
            ''
              install -m 444 -D ${contents}/TradeSkillMaster.desktop $out/share/applications/${tradeskillmaster.pname}.desktop
              substituteInPlace $out/share/applications/${tradeskillmaster.pname}.desktop \
                --replace-fail 'Exec=AppRun' 'Exec=${tradeskillmaster.pname}'

              install -m 444 -D ${contents}/tradeskillmaster.png $out/share/icons/hicolor/256x256/apps/${tradeskillmaster.pname}.png
            '';
        })
      ];

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/curseforge" = "curseforge.desktop";
        };
      };
    };
}
