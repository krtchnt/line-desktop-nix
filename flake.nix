{
  description = "LINE's desktop messenger on Linux, under Wine";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # For its Wine 11.0, which ./wine.patch is made for; see "Which Wine" in the
    # README.
    nixpkgs-wine.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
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
