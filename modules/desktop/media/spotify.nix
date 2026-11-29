{
  tack.inputs.spicetify-nix = {
    url = "gh:Gerg-L/spicetify-nix";
    group = "desktop";
  };
  exo.mods.media =
    {
      inputs',
      inputs,
      scheme,
      config,
      self',
      lib,
      ...
    }:
    let
      spicePkgs = inputs'.spicetify-nix.legacyPackages;
      cfg = config.programs.spicetify;
    in
    {
      imports = [ inputs.spicetify-nix.nixosModules.default ];
      config = lib.mkMerge [
        {
          programs.spicetify = {
            enable = true;
            theme = spicePkgs.themes.text;
            customColorScheme = with scheme.noHashtag; {
              accent = base0E;
              accent-active = base0D;
              accent-inactive = base03;
              banner = base0D;
              border-active = base0F;
              border-inactive = base01;
              header = base04;
              highlight = base03;
              main = base00;
              notification = base16;
              notification-error = base08;
              subtext = base04;
              text = base05;
            };
            enabledExtensions = with spicePkgs.extensions; [
              adblock
              hidePodcasts
            ];
          };
        }
        (lib.mkIf cfg.enable {
          forte.allowUnfree = [ "spotify" ];

          forte.persist.home.directories = [
            ".config/spotify"
            ".cache/spotify"
          ];

          perUser.onelock = {
            hj.systemd.services = {
              spotify = {
                enableDefaultPath = false;
                description = "spotify autostart";
                after = [ "graphical-session.target" ];
                wantedBy = [ "graphical-session.target" ];
                serviceConfig = {
                  Type = "simple";
                  ExecStart = "${lib.getExe cfg.spicedSpotify}";

                  # sandbox: user units need PrivateUsers to get fs namespaces
                  NoNewPrivileges = true;
                  PrivateUsers = true;
                  PrivateTmp = true;
                  ProtectSystem = "strict";
                  ProtectHome = "tmpfs";
                  # empty home; bind back only app data and the runtime dir
                  BindPaths = [
                    "-%h/.config/spotify"
                    "-%h/.cache/spotify"
                    "-%h/.cache/fontconfig"
                    "-%h/.cache/mesa_shader_cache"
                    "-%h/.cache/radv_builtin_shaders"
                    "-%t"
                  ];
                  # home data is bind-mounted from here; hide the backing store
                  InaccessiblePaths = [ "-/persist" ];
                  ProtectKernelTunables = true;
                  ProtectKernelModules = true;
                  ProtectKernelLogs = true;
                  ProtectControlGroups = true;
                  ProtectClock = true;
                  ProtectHostname = true;
                  ProtectProc = "invisible";
                  RestrictSUIDSGID = true;
                  RestrictRealtime = true;
                  LockPersonality = true;
                  RestrictAddressFamilies = [
                    "AF_UNIX"
                    "AF_INET"
                    "AF_INET6"
                    "AF_NETLINK"
                  ];
                  SystemCallArchitectures = "native";
                  UMask = "0077";
                };
              };
            };
            forte.hyprland.lua.window-rules =
              # lua
              ''
                hl.window_rule({
                  name      = "spotify",
                  match     = { class = "spotify" },
                  workspace = "5 silent",
                  scrolling_width = 0.5,
                })
              '';
          };

          perUser.pipi = {
            forte.hyprland.lua.window-rules = # lua
              ''
                hl.window_rule({
                  name            = "spotify",
                  match           = { class = "spotify" },
                  scrolling_width = 0.5,
                  opacity         = "0.9 override 0.9 override"
                })
              '';
            forte.xdg.desktopEntries = {
              "spotify" = {
                name = "Spotify";
                genericName = "Music Player";
                exec = "${self'.packages.vpnrun}/bin/vpnrun spotify %U";
                terminal = false;
                type = "Application";
                icon = "spotify";
                mimeType = [ "x-scheme-handler/discord" ];
                categories = [
                  "Audio"
                  "Music"
                  "Player"
                  "AudioVideo"
                ];
              };
            };
          };
        })
      ];
    };
}
