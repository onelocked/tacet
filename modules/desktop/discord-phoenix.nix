{
  tack.inputs = {
    discord-phoenix = {
      url = "https://dl.redeem.saarland/desktop/gd033504/discord-phoenix-linux-x64.AppImage";
      frozen = true;
      type = "fixed";
      group = "discord";
    };
    sunbird = {
      url = "https://assets.sunbird.tools/plugins/libphoenix-linux-x86_64.so";
      type = "fixed";
      group = "discord";
    };
  };
  perSystem =
    {
      pkgs,
      inputs,
      self',
      ...
    }:
    {
      packages.xdg-open-shim = pkgs.writeShellScriptBin "xdg-open" ''
        exec ${pkgs.systemd}/bin/systemd-run --user --collect --quiet -- ${pkgs.xdg-utils}/bin/xdg-open "$@"
      '';

      packages.discord-phoenix = pkgs.appimageTools.wrapType2 {
        pname = "discord-phoenix";
        version = "1.0";
        src = inputs.discord-phoenix;

        extraPkgs = p: [ p.libva ];

        profile = ''
          export PATH="${self'.packages.xdg-open-shim}/bin:$PATH"
          export LD_PRELOAD="${inputs.sunbird}"''${LD_PRELOAD:+:$LD_PRELOAD}
        '';

        extraInstallCommands = # bash
          ''
            contents=${
              pkgs.appimageTools.extract {
                pname = "discord-phoenix";
                version = "1.0";
                src = inputs.discord-phoenix;
              }
            }
            cp -r "$contents/usr/share" $out/share
            substituteInPlace $out/share/applications/com.discord.libdiscord.desktop \
              --replace-quiet 'Exec=AppRun' 'Exec=discord-phoenix'
          '';
      };
    };

  exo.mods.desktop =
    { self', pkgs, ... }:
    {
      hj.packages = [ self'.packages.discord-phoenix ];

      forte.persist.home.directories = [
        ".local/share/discord-phoenix"
        ".cache/radv_builtin_shaders"
      ];

      perUser.onelock = {
        forte.hyprland.lua.window-rules = # lua
          ''
            hl.window_rule({
              name            = "discord-phoenix",
              match           = { class = "com.discord.libdiscord" },
              scrolling_width = 0.5,
              workspace       = "5 silent",
              suppress_event  = "fullscreen maximize",
              fullscreen_state = "0 3",
            })
          '';
        hj.systemd.services = {
          discord-phoenix = {
            enableDefaultPath = false;
            description = "vesktop autostart";
            after = [ "graphical-session.target" ];
            wantedBy = [ "graphical-session.target" ];
            serviceConfig = {
              Type = "simple";
              ExecStart = "${self'.packages.discord-phoenix}/bin/discord-phoenix";
              Environment = "PATH=${self'.packages.xdg-open-shim}/bin:/run/current-system/sw/bin";

              NoNewPrivileges = true;
              PrivateUsers = true;
              PrivateTmp = true;
              ProtectSystem = "strict";
              ProtectHome = "tmpfs";
              BindPaths = [
                "-%h/.cache/radv_builtin_shaders"
                "-%h/.local/share/discord-phoenix"
                "-%h/.local/state/discord-phoenix"
                "-%h/.cache/fontconfig"
                "-%h/.cache/mesa_shader_cache"
                "-%h/.cache/radv_builtin_shaders"
                "-%t"
              ];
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
      };
      perUser.pipi =
        let
          discord-phoenix-alt = pkgs.writeShellScriptBin "discord-phoenix-alt" ''
            export XDG_DATA_HOME="''${XDG_DATA_HOME:-$HOME/.local/share}/discord-alt"
            export XDG_STATE_HOME="''${XDG_STATE_HOME:-$HOME/.local/state}/discord-alt"
            exec ${self'.packages.discord-phoenix}/bin/discord-phoenix "$@"
          '';
        in
        {
          forte.xdg.desktopEntries = {
            "com.discord.libdiscord" = {
              name = "Discord Phoenix";
              genericName = "0350am";
              exec = "${self'.packages.vpnrun}/bin/vpnrun ${self'.packages.discord-phoenix}/bin/discord-phoenix %U";
              terminal = false;
              type = "Application";
              icon = "com.discord.libdiscord";
              mimeType = [ "x-scheme-handler/discord" ];
            };
            "discord-alt" = {
              name = "Discord";
              genericName = "nevesomm";
              exec = "${self'.packages.vpnrun}/bin/vpnrun ${discord-phoenix-alt}/bin/discord-phoenix-alt %U";
              terminal = false;
              type = "Application";
              icon = "discord";
            };
          };
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                name            = "discord-phoenix",
                match           = { class = "com.discord.libdiscord" },
                scrolling_width = 0.5,
                workspace        = "6 silent",
                suppress_event  = "fullscreen maximize",
                fullscreen_state = "0 3",
              })
            '';
        };
    };
}
