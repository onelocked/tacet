{
  exo.mods.gaming = { constants, lib, ... }: {
    forte.gaming.mangohud = {
      enable = true;

      settings = {
        position = "top-left";
        hud_compact = true;
        round_corners = 0;
        font_size = 17;

        background_alpha = 0;
        fps = true;
        frametime = true;
        fps_limit = "60+30+0";
        fps_limit_method = "early";
        toggle_fps_limit = "Alt_L+f";
        horizontal = true;

        cpu_stats = true;

        gpu_stats = true;

        ram = true;
        vram = true;

        toggle_hud = "Alt_L+m";
      }
      // lib.optionalAttrs (constants.username == "pipi") {
        # single color for everything
        text_color = "a7a7a7";
        gpu_color = "a7a7a7";
        cpu_color = "a7a7a7";
        vram_color = "a7a7a7";
        ram_color = "a7a7a7";
        engine_color = "a7a7a7";
        io_color = "a7a7a7";
        frametime_color = "a7a7a7";
        media_player_color = "a7a7a7";
        wine_color = "a7a7a7";
        battery_color = "a7a7a7";
        network_color = "a7a7a7";
      };
    };
  };
  exo.skeleton =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib) mkIf mkOption types;

      cfg = config.forte.gaming.mangohud;

      settingsType =
        with types;
        (oneOf [
          bool
          int
          float
          str
          path
          (listOf (oneOf [
            int
            str
          ]))
        ]);

      renderOption =
        option:
        rec {
          int = toString option;
          float = int;
          path = int;
          bool = "0";
          string = option;
          list = lib.concatStringsSep "," (lib.lists.forEach option toString);
        }
        .${builtins.typeOf option};

      renderFormat =
        sep: suffix: attrs:
        attrs
        |> lib.mapAttrsToList (k: v: if lib.isBool v && v then k else "${k}=${renderOption v}")
        |> lib.concatStringsSep sep
        |> (str: str + suffix);

      renderSettings = renderFormat "\n" "\n";
      renderEnvString = renderFormat "," "";

    in
    {
      config = mkIf cfg.enable {
        hj.packages = [ cfg.package ];

        hj.environment.sessionVariables = {
          MANGOHUD_CONFIG = renderEnvString cfg.settings;
        };

        hj.xdg.config.files = {
          "MangoHud/MangoHud.conf" = mkIf (cfg.settings != { }) { text = renderSettings cfg.settings; };
        }
        // lib.mapAttrs' (
          n: v: lib.nameValuePair "MangoHud/${n}.conf" { text = renderSettings v; }
        ) cfg.settingsPerApplication;
      };
      options = {
        forte.gaming.mangohud = {
          enable = lib.mkEnableOption "Mangohud";

          package = lib.mkPackageOption pkgs "mangohud" { };

          settings = mkOption {
            type = with types; attrsOf settingsType;
            default = { };
            example = lib.literalExpression ''
              {
                output_folder = ~/Documents/mangohud/;
                full = true;
              }
            '';
            description = ''
              Configuration written to
              {file}`$XDG_CONFIG_HOME/MangoHud/MangoHud.conf`. See
              <https://github.com/flightlessmango/MangoHud/blob/master/data/MangoHud.conf>
              for the default configuration.
            '';
          };

          settingsPerApplication = mkOption {
            type = with types; attrsOf (attrsOf settingsType);
            default = { };
            example = {
              mpv = {
                no_display = true;
              };
            };
            description = ''
              Sets MangoHud settings per application.
              Configuration written to
              {file}`$XDG_CONFIG_HOME/MangoHud/{application_name}.conf`. See
              <https://github.com/flightlessmango/MangoHud/blob/master/data/MangoHud.conf>
              for the default configuration.
            '';
          };
        };
      };
    };
}
