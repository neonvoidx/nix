{ inputs, ... }:
{
  den.aspects.overlays.nixos =
    {
      config,
      lib,
      ...
    }:
    let
      multiverseConfig = config.multiverse or { };
      multiversePins = multiverseConfig.pins or { };
      hasMultiversePins = builtins.length (builtins.attrNames multiversePins) > 0;
    in
    {
      nixpkgs = {
        overlays =
          lib.optional hasMultiversePins (
            inputs.multiverse.lib.pinOverlay {
              pins = multiversePins;
              config = multiverseConfig.config or { allowUnfree = true; };
            }
          )
          ++ [
            (final: prev: {
              neonmono = prev.stdenv.mkDerivation {
                pname = "NeonMono";
                version = "0.1.3";

                src = ../../assets/fonts/neonmono;

                dontBuild = true;

                installPhase = ''
                  mkdir -p $out/share/fonts/truetype
                  cp -v $src/*.ttf $out/share/fonts/truetype/
                '';

                meta = {
                  description = "Custom Iosevka font build — NeonMono";
                  homepage = "https://github.com/neonvoidx/NeonMono";
                  license = final.lib.licenses.ofl;
                  platforms = final.lib.platforms.all;
                };
              };
            })
            (
              final: _prev:
              let
                xembsni-src = final.fetchFromGitHub {
                  owner = "jmylchreest";
                  repo = "xembsni";
                  rev = "7de94a2afdc8bed78afd448b4dbe49076de3b98a";
                  hash = "sha256-vtm9dzj9b7YMEntu76nqLNGlDMhVicWmQ5IjsmTFtRE=";
                };
              in
              {
                xembsni = final.rustPlatform.buildRustPackage {
                  pname = "xembsni";
                  version = "0.0.1";

                  src = xembsni-src;

                  cargoLock.lockFile = xembsni-src + "/Cargo.lock";

                  nativeBuildInputs = with final; [
                    pkg-config
                  ];

                  buildInputs = with final; [
                    libxcb
                    xcbutil
                    xcbutilimage
                    xcbutilkeysyms
                  ];

                  meta = with final.lib; {
                    description = "XEmbed to StatusNotifierItem tray bridge for Wayland";
                    homepage = "https://github.com/jmylchreest/xembsni";
                    license = licenses.mit;
                    platforms = platforms.linux;
                    mainProgram = "xembsni";
                  };
                };
              }
            )
            (final: prev: {
              eldritch-icon-theme = prev.stdenv.mkDerivation {
                pname = "eldritch-icon-theme";
                version = "20260529";

                src = final.fetchurl {
                  url = "https://github.com/eldritch-theme/icon-theme/releases/download/20260529/Eldritch-Suru-Cthulhu.tar.xz";
                  hash = "sha256-HilMQCo3vaZxz1LcCyV5/9SNZ536CkQ9c2c9b14mIbA=";
                };

                dontBuild = true;

                installPhase = ''
                  mkdir -p $out/share/icons
                  tar -xJf $src -C $out/share/icons
                '';

                meta = {
                  description = "Eldritch Suru Cthulhu icon theme";
                  homepage = "https://github.com/eldritch-theme/icon-theme";
                  license = final.lib.licenses.mit;
                  platforms = final.lib.platforms.all;
                };
              };
            })
            (final: prev: {
              # TODO: https://github.com/NixOS/nixpkgs/issues/606560
              devenv = prev.callPackage "${prev.path}/pkgs/by-name/de/devenv/package.nix" {
                nixVersions = prev.nixVersions // {
                  nixComponents_git = prev.nixVersions.nixComponents_git.overrideScope (
                    _: _: {
                      libgit2 = prev.libgit2;
                    }
                  );
                };
              };
            })
            (final: prev: {
              # TODO: https://github.com/NixOS/nixpkgs/pull/607502
              prusa-slicer = prev.prusa-slicer.overrideAttrs (old: {
                patches = (old.patches or [ ]) ++ [
                  (prev.writeText "prusa-slicer-fix-clang-warnings.patch" ''
                  --- a/src/libslic3r/AABBTreeLines.hpp
                  +++ b/src/libslic3r/AABBTreeLines.hpp
                  @@ -35,7 +35,7 @@
                       {
                           Vec<LineType::Dim, typename LineType::Scalar> nearest_point;
                           const LineType                               &line = lines[primitive_index];
                  -        squared_distance = line_alg::distance_to_squared(line, origin.template cast<typename LineType::Scalar>(), &nearest_point);
                  +        squared_distance = line_alg::distance_to_squared(line, Vec<LineType::Dim, typename LineType::Scalar>(origin.template cast<typename LineType::Scalar>()), &nearest_point);
                           return nearest_point.template cast<ScalarType>();
                       }
                   };
                  --- a/src/libslic3r/SupportSpotsGenerator.cpp
                  +++ b/src/libslic3r/SupportSpotsGenerator.cpp
                  @@ -502,7 +502,7 @@
                   
                       const Linef axis_at_0_0 = {{0, 0}, axis_direction.cast<double>()};
                   
                  -    const double distance = distance_to_infinite_squared(axis_at_0_0, centroid.cast<double>());
                  +    const double distance = distance_to_infinite_squared(axis_at_0_0, Vec2d(centroid.cast<double>()));
                       return moment_at_0_0 - area * distance;
                   }
                   
                  @@ -613,7 +613,7 @@
                       Vec2f centroid                = integrals.x_i / integrals.area;
                       float extreme_fiber_dist      = line_alg::distance_to(Linef(centroid.head<2>().cast<double>(),
                                                                                   (centroid.head<2>() + Vec2f(line_dir.y(), -line_dir.x())).cast<double>()),
                  -                                                          extreme_point.head<2>().cast<double>());
                  +                                                          Vec2d(extreme_point.head<2>().cast<double>()));
                   
                       float elastic_section_modulus = second_moment_of_area / extreme_fiber_dist;
                   
                  '')
                ];
              });
            })
          ];
      };
    };
}
