{
  exo.mods.desktop = { pkgs, ... }: {
    security.rtkit.enable = true;
    services = {
      pulseaudio.enable = false;
      pipewire = {
        enable = true;
        alsa = {
          enable = true;
          support32Bit = true;
        };
        pulse.enable = true;
        wireplumber.enable = true;
      };
    };
    perUser.pipi = {
      hj.systemd.services.qpwgraph = {
        description = "qpwgraph PipeWire patchbay";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        after = [
          "graphical-session.target"
          "pipewire.service"
        ];
        serviceConfig = {
          ExecStart = "${pkgs.qpwgraph}/bin/qpwgraph --minimized --activated /home/pipi/Documents/audio.qpwgraph";
          Restart = "on-failure";
          RestartSec = 2;
        };
      };
      services.pipewire.extraConfig = {
        pipewire."90-virtual-sinks" =
          let
            mkSink = name: extra: {
              name = "libpipewire-module-loopback";
              args = {
                "node.description" = name;
                "capture.props" = {
                  "node.name" = "${name}_sink";
                  "media.class" = "Audio/Sink";
                  "audio.position" = [
                    "FL"
                    "FR"
                  ];
                }
                // extra;
                "playback.props" = {
                  "node.name" = "${name}_out";
                  "node.passive" = true;
                  "node.dont-fallback" = true;
                  "audio.position" = [
                    "FL"
                    "FR"
                  ];
                  "target.object" =
                    "alsa_output.usb-Logitech_G_series_G435_Wireless_Gaming_Headset_202105190004-00.analog-stereo";
                };
              };
            };
          in
          {
            "context.modules" = [
              (mkSink "Private" { })
              (mkSink "Desktop" { "priority.session" = 3000; })
            ];
          };

        pipewire-pulse."91-chat-clients-private" = {
          "pulse.rules" = [
            {
              matches = [
                { "application.process.binary" = "~.*([Vv]esktop|[Ee]quibop|[Aa]yu[Gg]ram).*"; }
                { "application.name" = "~.*([Vv]esktop|[Ee]quibop|[Aa]yu[Gg]ram).*"; }
              ];
              actions.update-props = {
                "target.object" = "Private_sink";
              };
            }
          ];
        };
      };
    };
  };
}
