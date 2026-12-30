{ config, ... }:
{
  exo.configurations = {
    pipi = {
      user = "pipi";
      hardware = "pipi";
      theme = "dark";
      modules = with config.exo.mods; [
        media
        gaming
        vpn
        syncthing
      ];
      extraConfig = { lib, pkgs, ... }: {

        fileSystems."/home".neededForBoot = true;

        users.users.root.openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICkCeWsgSWc7pbDNm3rpBg6nmK7DEjI/6TrZaKR3ueOr shorekeeper"
        ];
        sops.defaultSopsFile = ../../.secrets/personal.yaml;

        forte.persist.enable = false;
        forte.xdg.termfilechooser.enable = false;
        forte.mpv.enable = lib.mkForce false;
        forte.mpv-image.enable = lib.mkForce false;
        forte.kitty.server.enable = false;
        forte.nautilus.enable = true;
        forte.gpu-screen-recorder.enable = true;
        forte.thumbnailer.enable = true;
        services.flatpak.enable = true;
        networking.enableIPv6 = false;

        systemd.services.sshd = {
          requires = [ "wireguard-vpn.service" ];
          after = [ "wireguard-vpn.service" ];
          serviceConfig.NetworkNamespacePath = "/var/run/netns/vpn";
        };
        hj.packages = with pkgs; [
          easyeffects
          qbittorrent
        ];
      };
    };
  };

  exo.hardware."pipi" =
    {
      modulesPath,
      pkgs,
      lib,
      config,
      ...
    }:
    {
      imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];
      hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
      boot.initrd.availableKernelModules = [
        "nvme"
        "xhci_pci"
        "ahci"
        "usbhid"
        "usb_storage"
        "sd_mod"
      ];
      boot.initrd.kernelModules = [ ];
      boot.kernelModules = [ "kvm-amd" ];
      boot.extraModulePackages = [ ];

      hardware.graphics = {
        enable32Bit = true;
        extraPackages = with pkgs; [
          nvidia-vaapi-driver
          nv-codec-headers-12
        ];
      };

      hardware.nvidia = {
        branch = "bleeding_edge";
        modesetting.enable = true;
        open = true;
        nvidiaSettings = false;

        powerManagement.enable = true;
        powerManagement.finegrained = false;

        nvidiaPersistenced = false;
      };

      services.xserver.videoDrivers = [ "nvidia" ]; # needed to  have nviida drivers enabled

      forte.allowUnfree = [
        "nvidia-x11"
        "nvidia-kernel-modules"
      ];

      environment.sessionVariables = {
        LIBVA_DRIVER_NAME = "nvidia";
        __GLX_VENDOR_LIBRARY_NAME = "nvidia";
        NVD_BACKEND = "direct";
      };
      services.lact.enable = true; # GPU fan control GUI with a daemon
      systemd.tmpfiles.settings."10-games" = {
        "/games".d = {
          mode = "0755";
          user = "pipi";
          group = "users";
        };
      };
    };

  exo.disko.pipi = {
    boot.kernel.sysctl = {
      "vm.swappiness" = 1;
    };

    disko.devices.disk.nixos = {
      device = "/dev/sda";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          esp = {
            name = "ESP";
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          root = {
            name = "root";
            size = "100%";
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "@" = {
                  mountpoint = "/";
                  mountOptions = [
                    "noatime"
                    "compress=zstd"
                  ];
                };
                "@home" = {
                  mountpoint = "/home";
                  mountOptions = [
                    "noatime"
                    "compress=zstd"
                  ];
                };
                "@nix" = {
                  mountpoint = "/nix";
                  mountOptions = [
                    "noatime"
                    "compress=zstd"
                  ];
                };
              };
            };
          };
        };
      };
    };
    disko.devices.disk.games = {
      device = "/dev/nvme0n1";
      type = "disk";
      content = {
        type = "btrfs";
        extraArgs = [ "-f" ];
        mountpoint = "/games";
        mountOptions = [
          "noatime"
          "compress=zstd"
          "nofail"
        ];
      };
    };
  };
}
