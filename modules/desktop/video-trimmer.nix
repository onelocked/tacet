{
  exo.mods.desktop =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      cfg = config.forte.video-trimmer;
    in
    {
      options.forte.video-trimmer = {
        enable = lib.mkEnableOption "video-trimmer" // {
          default = !config.forte.mpv.enable;
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.video-trimmer;
        };
      };
      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];

        xdg.mime.defaultApplications =
          [
            # Video
            "video/mp2t"
            "video/mp4"
            "video/mpeg"
            "video/ogg"
            "video/webm"
            "video/x-flv"
            "video/x-matroska"
            "video/x-msvideo"
          ]
          |> map (mime: lib.nameValuePair mime [ "org.gnome.gitlab.YaLTeR.VideoTrimmer.desktop" ])
          |> lib.listToAttrs;

        perUser.pipi = {
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                name  = "video-trimmer",
                match = { class = "org.gnome.gitlab.YaLTeR.VideoTrimmer" },
                float = true,
                size  = { 1840, 1100 },
              })
            '';
        };
      };
    };
}
