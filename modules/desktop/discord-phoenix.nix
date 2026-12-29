{
  tack.inputs = {
    discord-phoenix = {
      url = "https://stable.dl2.discordapp.net/distro/phoenix/stable/linux/x64/{version}/full.distro";
      type = "fixed";
      tag = "linux/x64/{version}/full.distro";
      tags_from = "https://raw.githubusercontent.com/sunbird-tools/sunbird/refs/heads/main/web/discord.json";
      group = "discord";
    };
    sunbird = {
      url = "https://github.com/sunbird-tools/sunbird/releases/download/{tag}/libphoenix-linux-x86_64.so";
      type = "fixed";
      group = "discord";
      tag = "v{version}";
    };
  };
  perSystem =
    { pkgs, inputs, ... }:
    {
      packages.discord-phoenix = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "discord-phoenix";
        version = "latest";
        src = inputs.discord-phoenix;

        nativeBuildInputs = with pkgs; [
          brotli
          autoPatchelfHook
          makeWrapper
          patchelf
          wrapGAppsHook3
        ];

        buildInputs = with pkgs; [
          alsa-lib
          atk
          at-spi2-atk
          at-spi2-core
          cairo
          dbus.lib
          expat
          fontconfig
          gdk-pixbuf
          glib
          glib-networking
          gsettings-desktop-schemas
          cups
          gtk3
          krb5.lib
          libgbm
          libglvnd
          libpulseaudio
          libva
          vulkan-loader
          libx11
          libxcb
          libxcomposite
          libxcursor
          libxdamage
          libxext
          libxfixes
          libxkbcommon
          libxrandr
          nspr
          nss
          pango
          pciutils
          pipewire
          shared-mime-info
          speechd-minimal
          stdenv.cc.cc.lib
          systemdLibs
          wayland
          curl

          #video playback
          gst_all_1.gstreamer.out
          gst_all_1.gst-plugins-base
          gst_all_1.gst-plugins-good
          gst_all_1.gst-plugins-bad
          gst_all_1.gst-libav

        ];

        autoPatchelfFlags = [ "--preserve-origin" ];

        dontUnpack = true;
        dontStrip = true;
        dontWrapGApps = true;

        installPhase = # bash
          ''
            mkdir -p $out/opt/discord-phoenix $out/bin
            brotli -d < $src | tar xf - --strip-components=1 -C $out/opt/discord-phoenix files
            chmod +x $out/opt/discord-phoenix/bin/discord-phoenix

            # The codec helper clears its environment and dlopens OpenH264 by fd,
            # so it must load libstdc++ before that happens.
            helper=$out/opt/discord-phoenix/lib/discord-phoenix/discord-openh264-helper
            if [[ -x "$helper" ]]; then
              patchelf --add-needed libstdc++.so.6 "$helper"
            fi

            install -Dm644 ${inputs.sunbird} $out/lib/libphoenix-linux-x86_64.so
            ln -s $out/opt/discord-phoenix/share $out/share
          '';

        preFixup = # bash
          ''
            makeWrapper $out/opt/discord-phoenix/bin/discord-phoenix $out/bin/discord-phoenix \
              --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath finalAttrs.buildInputs} \
              --prefix LD_LIBRARY_PATH : ${pkgs.addDriverRunpath.driverLink}/lib \
              --prefix XDG_DATA_DIRS : ${pkgs.addDriverRunpath.driverLink}/share \
              --set LD_PRELOAD "$out/lib/libphoenix-linux-x86_64.so" \
              --suffix VK_ADD_DRIVER_FILES : ${pkgs.addDriverRunpath.driverLink}/share/vulkan/icd.d \
              "''${gappsWrapperArgs[@]}" \
              --suffix XDG_DATA_DIRS : ${pkgs.shared-mime-info}/share \
              --suffix PATH : ${
                pkgs.lib.makeBinPath [
                  pkgs.xdg-utils
                  pkgs.zenity
                ]
              }
          '';
      });
    };

  exo.mods.media =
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
        hj.systemd.services =
          let
            xdg-open-shim = pkgs.writeShellScriptBin "xdg-open" ''
              exec ${pkgs.systemd}/bin/systemd-run --user --collect --quiet -- ${pkgs.xdg-utils}/bin/xdg-open "$@"
            '';
          in
          {
            discord-phoenix = {
              description = "discord autostart";
              after = [ "graphical-session.target" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = {
                Type = "simple";
                ExecStart = "${self'.packages.discord-phoenix}/bin/discord-phoenix";
                Environment = "PATH=${xdg-open-shim}/bin:/run/current-system/sw/bin";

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
              icon = "discord";
            };
            "discord-alt" = {
              name = "Discord Alt";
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

          hj.systemd.services = {
            discord-phoenix = {
              enableDefaultPath = false;
              description = "discord autostart";
              after = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = {
                Type = "simple";
                KillMode = "process";
                ExecStart = "${self'.packages.vpnrun}/bin/vpnrun ${self'.packages.discord-phoenix}/bin/discord-phoenix";
              };
            };
          };
        };
    };
}
