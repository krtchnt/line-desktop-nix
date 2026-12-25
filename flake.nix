{
  description = "LINE's desktop messenger on Linux, under Wine";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # The last of NixOS 25.05, for its Wine 10.0. With newer ones LINE at times
    # minimises again as soon as it is restored, and has a white edge when
    # maximised; see "Which Wine" in the README.
    nixpkgs-wine.url = "github:NixOS/nixpkgs/ac62194c3917d5f474c1a844b6fd6da2db95077d";
    # The dev shell, `nix fmt` and the formatting check;
    # ./treefmt.nix adds to its formatters.
    devshell = {
      url = "github:fdnt7/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-wine,
      devshell,
    }:
    let
      inherit (nixpkgs) lib;
      systems = [ "x86_64-linux" ];
      # LINE is unfree, and the only such thing here
      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfreePredicate = package: lib.getName package == "line-desktop";
        };
      outputs = devshell.lib.mkOutputs { inherit self nixpkgs systems; } (_: {
        treefmt = ./treefmt.nix;
      });
    in
    outputs
    // {
      homeModules = rec {
        line-desktop = import ./home-manager.nix self;
        default = line-desktop;
      };

      packages = lib.genAttrs systems (system: {
        default = (pkgsFor system).callPackage ./package.nix {
          winePkgs = nixpkgs-wine.legacyPackages.${system};
        };
      });

      checks = lib.genAttrs systems (
        system:
        outputs.checks.${system}
        // {
          starts = (pkgsFor system).callPackage ./check.nix {
            line-desktop = self.packages.${system}.default;
          };
          starts-patched = (pkgsFor system).callPackage ./check.nix {
            line-desktop = self.packages.${system}.default.override { patchQt = true; };
          };
        }
      );
    };
}
