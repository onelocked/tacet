{
  exo.mods.desktop =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.forte.thumbnailer;
    in
    {
      options.forte.thumbnailer = {
        enable = lib.mkEnableOption "thumbnailer";
      };
      config = lib.mkIf cfg.enable {
        environment.systemPackages = with pkgs; [
          ffmpeg-headless
          ffmpegthumbnailer
          gdk-pixbuf
        ];
        environment.pathsToLink = [ "share/thumbnailers" ];
      };
    };
}
