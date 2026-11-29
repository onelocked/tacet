{
  exo.mods.desktop =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.forte.nautilus;
    in
    {
      options.forte.nautilus = {
        enable = lib.mkEnableOption "nautilus";
        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.nautilus;
          description = "the nautilus package to use";
        };

      };
      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];
        services.gvfs.enable = true;
        perUser.pipi = {
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                name  = "nautilus",
                match = { class = "org.gnome.Nautilus" },
                float = true,
                size  = "1600 850",
              })
            '';
        };
      };
    };
}
