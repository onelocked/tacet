{
  exo.mods.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.forte.xdg.termfilechooser;
      iniFormat = lib.generators.toINI { };
    in
    {
      config = lib.mkIf (cfg.enable && config.forte.yazi.enable) {
        xdg.portal = {
          extraPortals = [ pkgs.xdg-desktop-portal-termfilechooser ];
          config.common = {
            "org.freedesktop.impl.portal.FileChooser" = lib.mkForce [ "termfilechooser" ];
          };
        };
        hj.xdg.config.files = {
          "xdg-desktop-portal-termfilechooser/config" = {
            generator = iniFormat;
            value = {
              filechooser = {
                cmd = cfg.yazi-wrapper;
                default_dir = "${config.hj.directory}/Downloads";
                open_mode = "default";
                save_mode = "default";
                create_help_file = 1;
              };
            };
          };
        };
        forte.hyprland.lua.window-rules = # lua
          ''
            hl.window_rule({
              name             = "yazi-filechooser",
              match            = { class = "FileChooser" },
              float            = true,
              size             = { 1600, 1000 },
              opacity          = "1 override",
              fullscreen_state = "0 1",
            })
          '';
      };

      options.forte.xdg.termfilechooser = {
        enable = lib.mkEnableOption "xdg-termfilechooser" // {
          default = true;
        };
        yazi-wrapper = lib.mkOption {
          type = lib.types.package;
          default =
            pkgs.writeShellScript "yazi-wrapper" # bash
              ''
                set -e

                if [ "$6" -ge 4 ]; then
                    set -x
                fi

                multiple="$1"
                directory="$2"
                save="$3"
                path="$4"
                out="$5"

                command="${lib.getExe config.forte.kitty.package} --app-id=FileChooser -e ${lib.getExe config.forte.yazi.package}"

                if [ "$save" = "1" ]; then
                    export YAZI_CHOOSER_SAVE=1
                    set -- --chooser-file="$out" "$path"
                elif [ "$directory" = "1" ]; then
                    set -- --chooser-file="$out" --cwd-file="$out"".1" "$path"
                elif [ "$multiple" = "1" ]; then
                    set -- --chooser-file="$out" "$path"
                else
                    set -- --chooser-file="$out" "$path"
                fi

                for arg in "$@"; do
                    escaped=$(printf "%s" "$arg" | sed 's/"/\\"/g')
                    command="$command \"$escaped\""
                done

                sh -c "$command"

                if [ "$directory" = "1" ]; then
                    if [ ! -s "$out" ] && [ -s "$out"".1" ]; then
                        cat "$out"".1" > "$out"
                        rm "$out"".1"
                    else
                        rm "$out"".1"
                    fi
                fi
              '';
          description = "Wrapper for yazi";
        };
      };

    };
}
