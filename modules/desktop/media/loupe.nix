{
  exo.mods.media =
    {
      self',
      lib,
      config,
      ...
    }:
    let
      cfg = config.forte.loupe;
    in
    {
      options.forte.loupe = {
        enable = lib.mkEnableOption "loupe" // {
          default = !config.forte.mpv-image.enable;
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = self'.packages.loupe;
        };
      };
      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];
        xdg.mime.defaultApplications =
          [
            # Image
            "image/bmp"
            "image/gif"
            "image/jpeg"
            "image/jpg"
            "image/png"
            "image/tiff"
            "image/vnd.microsoft.icon"
            "image/webp"
          ]
          |> map (mime: lib.nameValuePair mime [ "org.gnome.Loupe.desktop" ])
          |> lib.listToAttrs;

        perUser.pipi = {
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                name  = "loupe",
                match = { class = "org.gnome.Loupe" },
                float = true,
                size  = "1900 1080",
              })
            '';
        };
      };
    };

  perSystem =
    { pkgs, ... }:
    {
      remotePackages.loupe = pkgs.loupe.overrideAttrs (oldAttrs: {
        doCheck = false;
        postPatch =
          (oldAttrs.postPatch or "")
          # nix
          + ''
            substituteInPlace src/widgets/edit/crop.ui \
              --replace-fail '"yes">5:4</attribute>' '"yes">43:18</attribute>' \
              --replace-fail '"yes">4:3</attribute>'  '"yes">32:9</attribute>' \
              --replace-fail '"yes">_5:4</property>'  '"yes">_43:18</property>' \
              --replace-fail '"yes">_4:3</property>'  '"yes">_32:9</property>'

            substituteInPlace src/widgets/edit/crop_selection.rs \
              --replace-fail 'Self::R5to4 => Some((5, 4)),'  'Self::R5to4 => Some((43, 18)),' \
              --replace-fail 'Self::R4to3 => Some((4, 3)),'  'Self::R4to3 => Some((32, 9)),'
          '';
      });
    };
}
