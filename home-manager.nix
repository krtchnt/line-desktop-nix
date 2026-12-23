self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.line-desktop;
  package = cfg.package.override { inherit (cfg) dpi patchQt thaiFont; };
in
{
  options.programs.line-desktop = {
    enable = lib.mkEnableOption "LINE's desktop messenger, run under Wine";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "line-desktop-nix.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The package providing {command}`line-desktop`, before the options below are applied to it.";
    };

    dpi = lib.mkOption {
      type = lib.types.ints.positive;
      default = 96;
      example = 120;
      description = ''
        How large LINE draws itself: 96 times the scale of the screen, so 120
        for 125%. For desktops that leave scaling to X11 programs themselves.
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

    thaiFont = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "Sarabun";
      description = ''
        The family of an installed font to show Thai in. By default this is the
        Noto Sans Thai that comes with this package.

        Bold needs a family with a file of its own for it. Of a variable font,
        as Noto is in Nixpkgs, Wine sees only the regular weight.
      '';
    };

    autostart = lib.mkEnableOption "starting LINE at login";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    xdg.configFile."autostart/line-desktop.desktop" = lib.mkIf cfg.autostart {
      source = "${package}/share/applications/line-desktop.desktop";
    };
  };
}
