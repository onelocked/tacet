{
  exo.mods.gaming =
    { constants, self', ... }:
    {
      perUser.onelock = {
        hj.packages = [ self'.packages.rungame ];

        boot.kernel.sysctl."dev.tty.legacy_tiocsti" = 0;

        systemd.tmpfiles.settings."10-localshare" = {
          "${constants.username}/.local/share".d = {
            mode = "0700";
            user = constants.username;
            group = "users";
          };
        };

        systemd.tmpfiles.settings."10-umu" = {
          "/games/umu".d = {
            mode = "0700";
            user = constants.username;
            group = "users";
          };
        };
      };
    };

  perSystem =
    { pkgs, self', ... }:
    {
      packages.rungame = pkgs.writeShellApplication {
        name = "rungame";
        runtimeInputs = with pkgs; [
          umu-launcher
          mangohud
          bubblewrap
        ];
        text = # bash
          ''
            usage() {
              echo "usage: rungame [--network] [--proton ge|cachyos|dw|<path>] <game.exe> [args...]" >&2
              exit 2
            }

            network=0
            proton_path=""
            while [ "$#" -gt 0 ]; do
              case "$1" in
                --network) network=1; shift ;;
                --proton)
                  [ "$#" -ge 2 ] || usage
                  case "$2" in
                    ge | proton-ge) proton_path="${self'.packages.proton-ge.steamcompattool}" ;;
                    cachyos | proton-cachyos) proton_path="${self'.packages.proton-cachyos.steamcompattool}" ;;
                    dw | proton-dw) proton_path="${self'.packages.proton-dw.steamcompattool}" ;;
                    *)
                      [ -d "$2" ] || {
                        echo "rungame: unknown proton '$2'" >&2
                        usage
                      }
                      proton_path="$2"
                      ;;
                  esac
                  shift 2
                  ;;
                --) shift; break ;;
                -*) echo "rungame: unknown option '$1'" >&2; usage ;;
                *) break ;;
              esac
            done

            [ "$#" -gt 0 ] || usage

            export PROTONPATH="''${proton_path:-''${PROTONPATH:-${self'.packages.proton-ge.steamcompattool}}}"
            export UMU_RUNTIME_UPDATE="''${UMU_RUNTIME_UPDATE:-0}"

            export GAMEID="''${GAMEID:-umu-default}"
            export RUNGAME_PREFIX="''${RUNGAME_PREFIX:-/games/umu}"
            export WINEPREFIX="''${WINEPREFIX:-$RUNGAME_PREFIX/$GAMEID}"
            export PROTON_ENABLE_WAYLAND="''${PROTON_ENABLE_WAYLAND:-1}"

            umu_data="$RUNGAME_PREFIX/umu-data/umu"
            shader_cache="$RUNGAME_PREFIX/shader-cache"

            mkdir -p "$WINEPREFIX" \
              "$umu_data" \
              "$shader_cache/mesa" \
              "$shader_cache/mesa_db" \
              "$shader_cache/nvidia" \
              "$shader_cache/nv" \
              "$HOME/.cache/umu-protonfixes" \
              "$HOME/.cache/winetricks"

            bwrap=(
              --die-with-parent
              --unshare-all
              --clearenv
              --ro-bind /nix/store /nix/store
              --ro-bind /etc /etc
              --ro-bind-try /bin /bin
              --ro-bind-try /run/current-system/sw /run/current-system/sw
              --ro-bind-try /run/opengl-driver /run/opengl-driver
              --ro-bind-try /run/opengl-driver-32 /run/opengl-driver-32
              --ro-bind-try /run/udev /run/udev
              --ro-bind-try /sys /sys
              --proc /proc
              --dev /dev
              --dev-bind-try /dev/dri /dev/dri
              --dev-bind-try /dev/nvidia0 /dev/nvidia0
              --dev-bind-try /dev/nvidiactl /dev/nvidiactl
              --dev-bind-try /dev/nvidia-uvm /dev/nvidia-uvm
              --dev-bind-try /dev/nvidia-modeset /dev/nvidia-modeset
              --size 2147483648
              --tmpfs /dev/shm
              --size 2147483648
              --tmpfs /tmp
              --size 536870912
              --tmpfs "$HOME"
              --bind "$WINEPREFIX" "$WINEPREFIX"
              --bind /games/Downloads /games/Downloads
              --bind "$umu_data" "$HOME/.local/share/umu"
              --bind "$HOME/.cache/umu-protonfixes" "$HOME/.cache/umu-protonfixes"
              --bind "$HOME/.cache/winetricks" "$HOME/.cache/winetricks"
              --bind "$shader_cache/mesa" "$HOME/.cache/mesa_shader_cache"
              --bind "$shader_cache/mesa_db" "$HOME/.cache/mesa_shader_cache_db"
              --bind "$shader_cache/nvidia" "$HOME/.cache/nvidia"
              --bind "$shader_cache/nv" "$HOME/.nv"
              --ro-bind-try "$HOME/.config/MangoHud" "$HOME/.config/MangoHud"
              --ro-bind-try "$HOME/.config/fontconfig" "$HOME/.config/fontconfig"
              --ro-bind-try "$HOME/.local/share/fonts" "$HOME/.local/share/fonts"
              --setenv HOME "$HOME"
              --setenv USER "$(id -un)"
              --setenv LOGNAME "$(id -un)"
              --setenv PATH "/run/current-system/sw/bin:$PATH"
              --setenv TMPDIR /tmp
              --setenv PROTONPATH "$PROTONPATH"
              --setenv UMU_RUNTIME_UPDATE "$UMU_RUNTIME_UPDATE"
              --setenv GAMEID "$GAMEID"
              --setenv RUNGAME_PREFIX "$RUNGAME_PREFIX"
              --setenv WINEPREFIX "$WINEPREFIX"
              --setenv PROTON_ENABLE_WAYLAND "$PROTON_ENABLE_WAYLAND"
            )

            # Only expose actual controllers, not every evdev device.
            gamepads=()
            for dev in /dev/input/event* /dev/input/js*; do
              [ -e "$dev" ] || continue
              props="$(${pkgs.systemd}/bin/udevadm info -q property -n "$dev" 2>/dev/null || true)"
              if grep -q '^ID_INPUT_JOYSTICK=1$' <<<"$props"; then
                gamepads+=(--dev-bind "$dev" "$dev")
              fi
            done
            bwrap+=("''${gamepads[@]}")

            # --clearenv drops graphics tuning; forward it explicitly.
            # compgen -e is empty on this bash, -v includes imported env vars.
            for var in $(compgen -v | grep -E '^(PROTON_|DXVK_|VKD3D_|WINEDLLOVERRIDES$|MANGOHUD|SDL_)' || true); do
              bwrap+=(--setenv "$var" "''${!var}")
            done

            if [ -n "''${XDG_RUNTIME_DIR:-}" ]; then
              bwrap+=(
                --size 67108864
                --tmpfs "$XDG_RUNTIME_DIR"
                --setenv XDG_RUNTIME_DIR "$XDG_RUNTIME_DIR"
              )
              for sock in \
                "$XDG_RUNTIME_DIR/''${WAYLAND_DISPLAY:-}" \
                "$XDG_RUNTIME_DIR/wayland-0" \
                "$XDG_RUNTIME_DIR/pipewire-0"; do
                [ -S "$sock" ] && bwrap+=(--ro-bind "$sock" "$sock")
              done
              [ -d "$XDG_RUNTIME_DIR/pulse" ] && bwrap+=(--ro-bind "$XDG_RUNTIME_DIR/pulse" "$XDG_RUNTIME_DIR/pulse")
            fi

            [ -n "''${WAYLAND_DISPLAY:-}" ] && bwrap+=(--setenv WAYLAND_DISPLAY "$WAYLAND_DISPLAY")
            [ -n "''${PULSE_SERVER:-}" ] && bwrap+=(--setenv PULSE_SERVER "$PULSE_SERVER")
            [ -n "''${LANG:-}" ] && bwrap+=(--setenv LANG "$LANG")

            if [ -d /tmp/.X11-unix ]; then
              bwrap+=(--ro-bind /tmp/.X11-unix /tmp/.X11-unix)
            fi
            if [ -n "''${XAUTHORITY:-}" ] && [ -f "$XAUTHORITY" ]; then
              bwrap+=(--ro-bind "$XAUTHORITY" "$XAUTHORITY" --setenv XAUTHORITY "$XAUTHORITY")
            fi
            [ -n "''${DISPLAY:-}" ] && bwrap+=(--setenv DISPLAY "$DISPLAY")

            if [ "$network" = 1 ]; then
              bwrap+=(--share-net)
              [ -d /run/systemd/resolve ] && bwrap+=(--ro-bind /run/systemd/resolve /run/systemd/resolve)
            fi

            exec bwrap "''${bwrap[@]}" mangohud umu-run "$@"
          '';
      };
    };
}
