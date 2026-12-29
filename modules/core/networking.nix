{
  exo.core =
    {
      config,
      lib,
      server,
      ...
    }:
    {
      networking = {
        firewall.enable = lib.mkDefault true;
        networkmanager.enable = true;
      };

      forte.persist.root.directories = [ "/var/lib/NetworkManager" ];

      services.resolved.enable = true;

      services.avahi = lib.mkIf (!server) {
        enable = true;
        settings.publish."disable-publishing" = false;
        openFirewall = true;
        nssmdns4 = true;
      };

      # TCP fq optimisation
      boot = {
        kernelModules = [ "tcp_bbr" ];
        kernel.sysctl = {
          "net.ipv4.tcp_congestion_control" = "bbr";
          "net.core.default_qdisc" = "cake";
        };
      };

      sops.secrets."pipi/wifi/ssid" = { };
      sops.secrets."pipi/wifi/psk" = { };
      perUser.pipi = {
        networking.networkmanager = {
          ensureProfiles = {
            environmentFiles = [
              config.sops.secrets."pipi/wifi/ssid".path
              config.sops.secrets."pipi/wifi/psk".path
            ];
            profiles.home-wifi = {
              connection = {
                id = "home-wifi";
                type = "wifi";
                autoconnect = true;
              };
              wifi = {
                mode = "infrastructure";
                ssid = "$WIFI_SSID";
              };
              wifi-security = {
                key-mgmt = "wpa-psk";
                psk = "$WIFI_PSK";
              };
              ipv4 = {
                method = "auto";
                ignore-auto-dns = "true";
                dns = "1.1.1.1;8.8.8.8;77.88.8.8;77.88.8.1";
              };
              ipv6.method = "disabled";
            };
          };
        };
      };
    };
}
