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
      # LINE is unfree. Whether to allow that is up to whom it is for: config is
      # that of their Nixpkgs, and the versions are always the ones locked here.
      packageFor =
        { system, config }:
        (import nixpkgs { inherit system config; }).callPackage ./package.nix {
          winePkgs = nixpkgs-wine.legacyPackages.${system};
        };
      # Only for the checks
      tested =
        system:
        packageFor {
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
        line-desktop = import ./home-manager.nix packageFor;
        default = line-desktop;
      };

      # Not in packages, all of which `nix flake check` evaluates: it would fail
      # wherever unfree packages are not allowed.
      legacyPackages = lib.genAttrs systems (system: {
        line-desktop = packageFor {
          inherit system;
          config = { };
        };
      });

      checks = lib.genAttrs systems (
        system:
        outputs.checks.${system}
        // {
          starts = nixpkgs.legacyPackages.${system}.callPackage ./check.nix {
            line-desktop = tested system;
          };
          starts-patched = nixpkgs.legacyPackages.${system}.callPackage ./check.nix {
            line-desktop = (tested system).override { patchQt = true; };
          };
        }
      );
    };
}
