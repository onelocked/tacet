{
  exo.mods.vpn =
    {
      config,
      pkgs,
      self',
      lib,
      constants,
      ...
    }:
    {
      sops.secrets."pipi/amnezia/privateKey" = { };
      sops.secrets."pipi/amnezia/presharedKey" = { };
      sops.secrets."pipi/amnezia/endpoint" = { };

      networking.wireguard.interfaces.vpn = {
        type = "amneziawg";
        mtu = 1280;
        ips = [ "10.8.0.3/32" ];
        privateKeyFile = config.sops.secrets."pipi/amnezia/privateKey".path;

        interfaceNamespace = "vpn";

        preSetup = ''
          # create vpn namespace
          ${pkgs.iproute2}/bin/ip netns add vpn
          ${pkgs.iproute2}/bin/ip -n vpn link set lo up

          #create a dummy network interface to satisfy Party Animals network check
          ${pkgs.iproute2}/bin/ip -n vpn link add dummy0 type dummy
          ${pkgs.iproute2}/bin/ip -n vpn link set dummy0 up
          ${pkgs.iproute2}/bin/ip -n vpn addr add 192.168.99.2/24 dev dummy0
          ${pkgs.iproute2}/bin/ip -n vpn route add default via 192.168.99.1 dev dummy0 metric 1000 onlink

          # force disable ipv6
          ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.procps}/bin/sysctl -qw net.ipv6.conf.all.disable_ipv6=1
          ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.procps}/bin/sysctl -qw net.ipv6.conf.default.disable_ipv6=1
          ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.procps}/bin/sysctl -qw net.ipv6.conf.lo.disable_ipv6=1


          # veth pair between the host and the vpn namespace. This gives the
          # host a next hop into the namespace, so selected addresses can be
          # routed through WireGuard without exposing the whole VPN to the host.
          ${pkgs.iproute2}/bin/ip link del vpn-rtr 2>/dev/null || true
          ${pkgs.iproute2}/bin/ip link add vpn-rtr type veth peer name vpn-rtr-peer
          ${pkgs.iproute2}/bin/ip link set vpn-rtr-peer netns vpn

          ${pkgs.iproute2}/bin/ip addr add 10.200.0.1/30 dev vpn-rtr
          ${pkgs.iproute2}/bin/ip link set vpn-rtr mtu 1280 up
          ${pkgs.iproute2}/bin/ip -n vpn addr add 10.200.0.2/30 dev vpn-rtr-peer
          ${pkgs.iproute2}/bin/ip -n vpn link set vpn-rtr-peer mtu 1280 up

          # Route only the selected hosts into the namespace
          ${
            [
              "192.168.1.239/32"
              "192.168.1.185/32"
              "10.13.37.216/32"
            ]
            |> map (cidr: "${pkgs.iproute2}/bin/ip route replace ${cidr} via 10.200.0.2 dev vpn-rtr")
            |> lib.join "\n"
          }
          # The namespace forwards the selected traffic into the tunnel.
          ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.procps}/bin/sysctl -qw net.ipv4.ip_forward=1
        '';
        postSetup = ''
          # NAT the host's traffic to the tunnel address so the VPN server
          # knows where to send replies.
          ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.iptables}/bin/iptables -t nat -C POSTROUTING -s 10.200.0.0/30 -o vpn -j MASQUERADE 2>/dev/null || ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.iptables}/bin/iptables -t nat -A POSTROUTING -s 10.200.0.0/30 -o vpn -j MASQUERADE

          ${pkgs.iproute2}/bin/ip netns exec vpn ${pkgs.amneziawg-tools}/bin/awg set vpn peer ywA26hAH0y9Wg6RlRAO4N47DI7Gx3JP/7h3GVZSkpFI= endpoint "$(cat ${
            config.sops.secrets."pipi/amnezia/endpoint".path
          })"
        '';
        postShutdown = ''
          ${pkgs.iproute2}/bin/ip netns del vpn || true
          ${pkgs.iproute2}/bin/ip link del vpn-rtr 2>/dev/null || true
        '';

        extraOptions = {
          Jc = 5;
          Jmin = 23;
          Jmax = 64;
          S1 = 0;
          S2 = 0;
          H1 = 1;
          H2 = 2;
          H3 = 3;
          H4 = 4;
        };

        peers = [
          {
            publicKey = "ywA26hAH0y9Wg6RlRAO4N47DI7Gx3JP/7h3GVZSkpFI=";
            presharedKeyFile = config.sops.secrets."pipi/amnezia/presharedKey".path;
            allowedIPs = [
              "0.0.0.0/0"
              "192.168.1.239/32"
              "192.168.1.185/32"
              "10.13.37.216/32"
              "77.88.8.8/32"
              "77.88.8.1/32"
              "1.1.1.1/32"
              "8.8.8.8/32"
            ];
            persistentKeepalive = 25;
          }
        ];
      };

      # DNS for programs run inside the namespace
      environment.etc."netns/vpn/resolv.conf".text = ''
        nameserver 1.1.1.1
        nameserver 8.8.8.8
        nameserver 77.88.8.8
        nameserver 77.88.8.1
      '';

      users.groups.vpn = { };
      users.users.${constants.username}.extraGroups = [ "vpn" ];

      security.wrappers.vpnns = {
        source = "${self'.packages.vpnns}/bin/vpnns";
        owner = "root";
        group = "vpn";
        setuid = true;
        permissions = "u+rx,g+rx,o-rwx";
      };
      environment.systemPackages = [ self'.packages.vpnrun ];
    };
  perSystem = { pkgs, ... }: {
    packages = {
      vpnrun = pkgs.writeShellScriptBin "vpnrun" ''
        exec /run/wrappers/bin/vpnns "$@"
      '';
      vpnns = pkgs.stdenv.mkDerivation {
        pname = "vpnns";
        version = "1.0";
        src =
          pkgs.writeText "vpnns.c" # c
            ''
              // vpnns — join the "vpn" network namespace as the calling user, then exec.
              //
              // Installed setuid-root by security.wrappers. The only privileged operation is
              // setns()/unshare()/mount(); all privileges are dropped before exec, so the
              // target program runs as the invoking user with their own environment, cgroup
              // and session intact. No sandboxing, no seccomp, no capability stripping.
              #define _GNU_SOURCE
              #include <fcntl.h>
              #include <sched.h>
              #include <stdio.h>
              #include <unistd.h>
              #include <sys/mount.h>

              #define NETNS_PATH "/run/netns/vpn"
              #define RESOLV_SRC "/etc/netns/vpn/resolv.conf"
              #define RESOLV_DST "/etc/resolv.conf"

              int main(int argc, char **argv) {
                if (argc < 2) {
                  fprintf(stderr, "usage: vpnns CMD [ARGS...]\n");
                  return 2;
                }
                if (geteuid() != 0) {
                  fprintf(stderr, "vpnns: must be setuid root (use /run/wrappers/bin/vpnns)\n");
                  return 1;
                }

                uid_t ruid = getuid();
                gid_t rgid = getgid();

                int fd = open(NETNS_PATH, O_RDONLY | O_CLOEXEC);
                if (fd < 0) {
                  perror("vpnns: open " NETNS_PATH);
                  return 1;
                }
                if (setns(fd, CLONE_NEWNET) < 0) {
                  perror("vpnns: setns");
                  return 1;
                }
                close(fd);

                // Private mount namespace so the host keeps systemd-resolved's resolv.conf.
                // This is mount isolation only: no filesystem restrictions are applied.
                if (unshare(CLONE_NEWNS) < 0) {
                  perror("vpnns: unshare");
                  return 1;
                }
                if (mount(NULL, "/", NULL, MS_REC | MS_PRIVATE, NULL) < 0) {
                  perror("vpnns: mount private");
                  return 1;
                }
                if (mount(RESOLV_SRC, RESOLV_DST, NULL, MS_BIND, NULL) < 0) {
                  perror("vpnns: bind " RESOLV_SRC);
                  return 1;
                }

                // Permanently drop root. Supplementary groups are inherited from the caller.
                if (setresgid(rgid, rgid, rgid) < 0) {
                  perror("vpnns: setresgid");
                  return 1;
                }
                if (setresuid(ruid, ruid, ruid) < 0) {
                  perror("vpnns: setresuid");
                  return 1;
                }

                execvp(argv[1], &argv[1]);
                perror("vpnns: execvp");
                return 1;
              }
            '';
        dontUnpack = true;
        buildPhase = ''
          $CC -O2 -Wall -Wextra -o vpnns "$src"
        '';
        installPhase = ''
          install -Dm755 vpnns $out/bin/vpnns
        '';
      };
    };
  };
}
