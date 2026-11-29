{
  exo.mods.desktop =
    { lib, config, ... }:
    {
      forte.yazi.settings = {
        open = {
          prepend_rules = [
            {
              mime = "image/*";
              use = [
                "open"
                "images"
              ];
            }
            {
              mime = "video/*";
              use = [
                "open"
                "videos"
              ];
            }
          ];
        };
        opener =
          let
            mkOpener = desc: run: { inherit desc run; };
          in
          {
            images = [
              (mkOpener "Set Wallpaper" "${config.forte.quickshell.package}/bin/tuishell ipc call wallpaper set %s")
              (mkOpener "Open with Loupe" "${lib.getExe config.forte.loupe.package} %s")
            ];
          };
      };
    };
}
