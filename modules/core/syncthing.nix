{
  exo.mods.syncthing =
    {
      config,
      lib,
      constants,
      hostName,
      ...
    }:
    let
      deviceIds = {
        firekeeper = "7CLYZ5Q-7IBXGBQ-6KEKWVE-5BQ5EFK-OLIJ6QX-Q6IONFQ-CZ4PJ6L-H5WG7QT";
        lucatiel = "WZ7DENW-COLT3O6-ZEL2PMS-GLOIWVJ-LSHUCYF-P6XDEZZ-IFKPH4B-3X2DWQC";
        pipi = "X62HKVV-LDEDZ2J-ZPP4HVW-FGNQRB3-Z3X272T-NXP4E7L-VNLIU2P-OPLVEQQ";
      };
      addresses = {
        firekeeper = [ "tcp://192.168.1.185:22000" ];
        lucatiel = [ "tcp://10.13.37.216:22000" ];
        pipi = [ "tcp://10.8.0.3:22000" ];
      };
      user = constants.username;
      group = config.users.users.${user}.group;
      isPipi = hostName == "pipi";
    in
    {
      sops.secrets."syncthing-${hostName}-cert" = {
        sopsFile = ../../.secrets/syncthing.yaml;
        owner = user;
        inherit group;
      };
      sops.secrets."syncthing-${hostName}-key" = {
        sopsFile = ../../.secrets/syncthing.yaml;
        owner = user;
        inherit group;
      };

      services.syncthing = {
        enable = true;
        inherit user group;
        guiAddress = "unix:///run/syncthing/syncthing.sock";
        dataDir = "${constants.homedir}/.config/syncthing";
        configDir = "${constants.homedir}/.config/syncthing";
        databaseDir = "${constants.homedir}/.config/syncthing";
        cert = config.sops.secrets."syncthing-${hostName}-cert".path;
        key = config.sops.secrets."syncthing-${hostName}-key".path;
        settings = {
          devices = lib.mapAttrs (name: id: {
            inherit id;
            addresses = if name == hostName then [ "dynamic" ] else addresses.${name};
          }) deviceIds;
          folders."nightreign-mods" = {
            id = "nightreign-mods";
            label = "nightreign-mods";
            path = "${constants.homedir}/Documents/nightreign-mods";
            type = if isPipi then "receiveonly" else "sendreceive";
            devices = builtins.attrNames deviceIds;
          };
          options = {
            globalAnnounceEnabled = false;
            globalAnnounceServers = [ ];
            localAnnounceEnabled = false;
            relaysEnabled = false;
            natEnabled = false;
            crashReportingEnabled = false;
            urAccepted = -1;
            autoUpgradeIntervalH = 0;
            startBrowser = false;
            listenAddresses = [ "tcp://0.0.0.0:22000" ];
          };
        };
      };

      networking.firewall.allowedTCPPorts = [ 22000 ];
      forte.persist.home.directories = [ ".config/syncthing" ];

      systemd.services.syncthing = {
        requires = lib.optional isPipi "wireguard-vpn.service";
        after = lib.optional isPipi "wireguard-vpn.service";
        serviceConfig = {
          RuntimeDirectoryMode = "0700";
        }
        // lib.optionalAttrs isPipi {
          NetworkNamespacePath = "/var/run/netns/vpn";
          PrivateUsers = lib.mkForce false;
        };
      };
      systemd.services.syncthing-init = lib.mkIf isPipi {
        requires = [ "wireguard-vpn.service" ];
        after = [ "wireguard-vpn.service" ];
        serviceConfig.NetworkNamespacePath = "/var/run/netns/vpn";
      };
    };
}
