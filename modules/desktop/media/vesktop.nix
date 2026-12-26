{
  exo.skeleton =
    {
      pkgs,
      lib,
      config,
      self',
      ...
    }:
    let
      cfg = config.forte.vesktop;
      jsonFormat = lib.generators.toJSON { };
      theme-repo = pkgs.fetchgit {
        url = "https://codeberg.org/onelock/system-24-with-custom-pallete.git";
        rev = "6666c1b0700a78ff64a98bf9480bc03a4a74c150";
        hash = "sha256-M+ud0Bg597/ZSTc5bEgQ17cyDHGG26BQGemiMDe5rF4=";
      };
    in
    {
      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];
        hj.xdg.config.files = lib.mkIf (cfg.settings != { }) {
          "vesktop/settings.json" = {
            generator = jsonFormat;
            value = cfg.settings;
          };
          "vesktop/settings/settings.json" = {
            generator = jsonFormat;
            value = cfg.vencord-settings;
          };
          "vesktop/themes/dark.css".source = "${theme-repo}/system24.theme-dark.css";
        };

        forte.persist.home.directories = [ ".config/vesktop" ];

        perUser.pipi = {
          forte.xdg.desktopEntries = {
            "vesktop" = {
              name = "Vesktop";
              genericName = "0350am";
              exec = "${self'.packages.vpnhost}/bin/vpnhost vesktop %U";
              terminal = false;
              type = "Application";
              icon = "vesktop";
              mimeType = [ "x-scheme-handler/discord" ];
            };
          };
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                name             = "vesktop",
                match            = { class = "vesktop" },
                scrolling_width  = 0.5,
                workspace        = "6 silent",
                suppress_event = "fullscreen maximize",
                fullscreen_state = "0 3",
              })
            '';
          hj.systemd.services = {
            vesktop = {
              enableDefaultPath = false;
              description = "vesktop autostart";
              after = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = {
                Type = "simple";
                KillMode = "process";
                ExecStart = "${self'.packages.vpnhost}/bin/vpnhost ${lib.getExe cfg.package}";
              };
            };
          };
        };
      };
      options.forte.vesktop = {
        enable = lib.mkEnableOption "vesktop";
        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.vesktop.override { withMiddleClickScroll = true; };
        };
        settings = lib.mkOption {
          type = lib.types.attrs;
          default = { };
        };
        vencord-settings = lib.mkOption {
          type = lib.types.attrs;
          default = { };
        };
      };
    };
}
