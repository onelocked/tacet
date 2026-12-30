{ config, ... }:
{
  tack.inputs.rclip-sync.url = "gh:onelocked/rclip-sync";
  exo.configurations = {
    firekeeper = {
      user = "onelock";
      hardware = "firekeeper";
      theme = "dark";
      modules = with config.exo.mods; [
        neovim
        media
        remote-access
        agents
        dev
        syncthing
      ];
      extraConfig =
        {
          lib,
          inputs',
          pkgs,
          config,
          ...
        }:
        {
          forte.ai-agents.omp.enable = true;
          forte.ai-agents.opencode.enable = true;
          forte.openssh.enable = lib.mkForce false;
          forte.opkssh.enable = true;
          sops.defaultSopsFile = ../../.secrets/personal.yaml;
          forte.jellyfin-tui.enable = false;

          forte.persist.home.directories = [
            ".ssh"
            ".local/share/.gnupg"
          ];

          forte.hyprland.lua.settings = # lua
            ''
              hl.monitor({
                output   = "HDMI-A-1",
                mode     = "3440x1440@100",
                position = "0x0",
                scale    = "1",
                bitdepth = 10,
                supports_wide_color = 1,
              })
              hl.config({
                render = {
                  cm_sdr_eotf = "srgb",
                  cm_enabled = true,
                  cm_auto_hdr = 0,
                  non_shader_cm = 2,
                },
              })
              hl.on("hyprland.start", function()
                hl.dispatch(hl.dsp.exec_cmd("sleep 5 && wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.6"))
              end)
            '';

          hj.files.".ssh/config".text = # bash
            ''
              Host Raspberry
                User onelock
                HostName 192.168.1.239

              Host gitea.onelock.org
                Port 2222
                IdentitiesOnly yes
                User git
                HostName gitea.onelock.org
                IdentityFile ~/.ssh/id_ed25519_gitea

              Host github.com
                IdentitiesOnly yes
                User git
                HostName github.com
                IdentityFile ~/.ssh/id_ed25519_github

              Host router
                User root
                HostName 192.168.1.1

              Host lucatiel
                User onelock
                HostName 10.13.37.216
                IdentityFile ~/.ssh/shorekeeper

              Host shorekeeper
                User onelock
                HostName vps.onelock.org
                LocalForward 2053 127.0.0.1:2053
                IdentityFile ~/.ssh/shorekeeper

              Host pipi
                User pipi
                HostName 10.8.0.3
                IdentityFile ~/.ssh/shorekeeper

              Host *
                IdentitiesOnly yes
            '';

          #rclip sync
          sops.secrets."wireguard/rclip-sync/firekeeper" = { };
          networking.wireguard.interfaces."rclip-sync" = {
            ips = [ "10.0.0.1/24" ];
            listenPort = 51820;
            privateKeyFile = config.sops.secrets."wireguard/rclip-sync/firekeeper".path;

            peers = [
              {
                name = "lucatiel";
                publicKey = "R+Dw+BaZ1v39J+r2HrsEuvFTNiDq+JWL//2z9CJqrTg=";
                allowedIPs = [ "10.0.0.2/32" ];
                endpoint = "10.13.37.216:51820";
              }
              {
                name = "dante";
                publicKey = "560//IBBTMUjOzNj65Eec9gXtGV8Roq2cJSp9M0vjRY=";
                allowedIPs = [ "10.0.0.3/32" ];
                endpoint = "192.168.1.209:51820";
              }
            ];
          };
          networking.firewall.allowedTCPPorts = [ 24837 ];
          networking.firewall.allowedUDPPorts = [ 51820 ];

          hj.systemd.services.rclip-sync = {
            description = "rclip-sync LAN clipboard sharing daemon";
            after = [ "graphical-session.target" ];
            partOf = [ "graphical-session.target" ];
            wantedBy = [ "graphical-session.target" ];
            path = [
              pkgs.iproute2
              pkgs.coreutils
              pkgs.gnugrep
            ];
            serviceConfig = {
              Type = "simple";
              ExecStartPre = pkgs.writeShellScript "wait-for-wg" ''
                for i in $(seq 1 30); do
                  ip -4 addr show dev rclip-sync | grep -q "inet 10.0.0.1/" && exit 0
                  sleep 1
                done
                echo "rclip-sync interface never came up" >&2
                exit 1
              '';
              ExecStart = "${inputs'.rclip-sync.packages.rclip-sync}/bin/rclip serve --bind 10.0.0.1 --peer 10.0.0.2 --peer 10.0.0.3";
              Restart = "on-failure";
              RestartSec = 5;
            };
          };
        };
    };
  };
  exo.hardware.firekeeper =
    {
      self',
      modulesPath,
      lib,
      config,
      wrapPackage,
      scheme,
      ...
    }:
    {
      imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

      powerManagement = {
        enable = true;
        cpuFreqGovernor = "ondemand";
        cpufreq.min = 800000;
      };

      boot.kernelModules = [
        "amd_pstate"
        "kvm-amd"
      ];
      boot.kernelParams = [ "amd_pstate=active" ];
      hardware.enableRedistributableFirmware = true;
      nixpkgs.config.rocmSupport = true;
      hardware.amdgpu.opencl.enable = true;
      boot.initrd.kernelModules = [ "amdgpu" ];
      boot.initrd.availableKernelModules = [
        "nvme"
        "xhci_pci"
        "usb_storage"
        "usbhid"
        "sd_mod"
      ];
      networking.interfaces.eno1.wakeOnLan.enable = true;
      hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

      hj.packages = with scheme; [
        (wrapPackage {
          package = self'.packages.amdgpu_top;
          binName = "gtop";
          files.configuration."theme.toml" = wrapPackage.toml {
            background = base00;
            primary = base07;
            title_primary = base0D;
            title_secondary = base08;
            highlight = base02;
            highlight_text = base07;
            highlight_inactive = base0F;
            secondary = base03;
            tertiary = base0C;
          };
          args = [
            "--theme"
            "${wrapPackage.out}/configuration/theme.toml"
          ];
        })
      ];
    };

  exo.disko.firekeeper = {
    boot.tmp.useTmpfs = true;
    boot.tmp.tmpfsSize = "75%";

    boot.kernel.sysctl = {
      "vm.swappiness" = 1;
    };
    disko.devices.nodev = {
      "/" = {
        fsType = "tmpfs";
        mountOptions = [
          "size=25%"
          "mode=755"
        ];
      };
    };

    disko.devices.disk.nixos = {
      device = "/dev/nvme0n1";
      type = "disk";
      content.type = "gpt";

      content.partitions.esp = {
        name = "ESP";
        size = "1G";
        type = "EF00";

        content = {
          type = "filesystem";
          format = "vfat";
          mountpoint = "/boot";
        };
      };

      content.partitions.root = {
        name = "root";
        size = "100%";

        content = {
          type = "btrfs";
          extraArgs = [ "-f" ];

          subvolumes = {
            "@persist" = {
              mountpoint = "/persist";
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

            "@swap" = {
              mountpoint = "/.swapvol";
              mountOptions = [ "noatime" ];
              swap = {
                swapfile.size = "8G";
              };
            };
          };
        };
      };
    };
  };
  tack.inputs.amdgpu_top = {
    url = "gh:onelocked/amdgpu_top";
    type = "fetch";
    group = "cli";
  };
  perSystem =
    { pkgs, inputs, ... }:
    {
      remotePackages.amdgpu_top = pkgs.rustPlatform.buildRustPackage {
        pname = inputs._meta.amdgpu_top.repo;
        version = inputs._meta.amdgpu_top.rev;

        src = inputs.amdgpu_top;

        cargoHash = "sha256-+TScYegf06UhCCaaHeW7A4dwLUkMqLJwssopMTEmknA=";

        buildNoDefaultFeatures = true;

        buildFeatures = [
          "tui"
          "libdrm_link"
        ];
        buildInputs = [ pkgs.libdrm ];

        doCheck = false;

        meta.mainProgram = "amdgpu_top";
      };

    };
}
