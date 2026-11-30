{
  exo.mods.desktop =
    {
      config,
      lib,
      self',
      hostName,
      ...
    }:
    {
      services.sunshine = {
        enable = true;
        autoStart = hostName == "lucatiel";
        capSysAdmin = true;
        openFirewall = true;
      };
      forte.persist.home = lib.mkIf config.services.sunshine.enable {
        directories = [ ".config/sunshine" ];
      };

      perUser.pipi = {
        hj.systemd.services = {
          sunshine = {
            enableDefaultPath = false;
            description = "sunshine autostart";
            after = [ "graphical-session.target" ];
            wantedBy = [ "graphical-session.target" ];
            serviceConfig = {
              Type = "simple";
              ExecStart = "${self'.packages.vpnrun}/bin/vpnrun ${config.security.wrapperDir}/sunshine";
            };
          };
        };
        forte.xdg.desktopEntries = {
          "dev.lizardbyte.app.Sunshine" = {
            name = "Sunshine (VPN)";
            genericName = "Game Stream Host";
            comment = "Sunshine running inside the VPN network namespace";
            exec = "${self'.packages.vpnrun}/bin/vpnrun ${config.security.wrapperDir}/sunshine";
            terminal = false;
            type = "Application";
            icon = "dev.lizardbyte.app.Sunshine";
            categories = [
              "RemoteAccess"
              "Network"
            ];
            settings = {
              StartupWMClass = "dev.lizardbyte.app.Sunshine";
              Keywords = "gamestream;stream;moonlight;remote play;";
            };
          };
        };
      };
    };
}
