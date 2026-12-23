self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.line-desktop;
  package = cfg.package.override { inherit (cfg) dpi; };
in
{
  options.programs.line-desktop = {
    enable = lib.mkEnableOption "LINE's desktop messenger, run under Wine";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "line-desktop-nix.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The package providing {command}`line-desktop`, before {option}`programs.line-desktop.dpi` is applied.";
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

    autostart = lib.mkEnableOption "starting LINE at login";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    xdg.configFile."autostart/line-desktop.desktop" = lib.mkIf cfg.autostart {
      source = "${package}/share/applications/line-desktop.desktop";
    };
  };
}
