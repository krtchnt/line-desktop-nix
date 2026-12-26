packageFor:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.line-desktop;
  package = cfg.package.override { inherit (cfg) patchQt; };
in
{
  options.programs.line-desktop = {
    enable = lib.mkEnableOption "LINE's desktop messenger, run under Wine";

    package = lib.mkOption {
      type = lib.types.package;
      default = packageFor {
        inherit (pkgs.stdenv.hostPlatform) system;
        # What is allowed here is allowed there, and nothing else is taken over
        config = lib.intersectAttrs {
          allowUnfree = null;
          allowUnfreePackages = null;
          allowUnfreePredicate = null;
          allowlistedLicenses = null;
          blocklistedLicenses = null;
        } pkgs.config;
      };
      defaultText = lib.literalMD "LINE as this flake locks it, if `nixpkgs.config` allows unfree packages";
      description = "The package providing {command}`line-desktop`, before {option}`programs.line-desktop.patchQt` is applied.";
    };

    acceptTerms = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether you agree to the [LY Corporation Common Terms of
        Use](https://terms.line.me/line_terms?lang=en), as LINE's own installer
        asks. This must be `true` to install LINE.
      '';
    };

    patchQt = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to space letters evenly, by changing one byte in the copy of Qt
        that comes with LINE. Otherwise their widths are rounded to whole
        pixels, which leaves small gaps within words, most visibly in Thai.

        LINE itself is not changed and runs with it as of 9.14.0, but the
        signature of that file no longer matches, to which LINE might object.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.acceptTerms;
        message = ''
          You must agree to the LY Corporation Common Terms of Use to install LINE.
          Read https://terms.line.me/line_terms?lang=en and set
          `programs.line-desktop.acceptTerms` to `true` if you agree.
        '';
      }
    ];
    home.packages = [ package ];
  };
}
