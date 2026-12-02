{
  exo.mods.dev =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.forte.sandbox;

      sandbox = pkgs.writeShellApplication {
        name = "sandbox";
        runtimeInputs = with pkgs; [
          bubblewrap
          coreutils
        ];
        text = ''
          usage() {
            cat <<EOF
          Usage: sandbox [--net] <command> [args...]

          Run <command> in a bubblewrap sandbox with an empty home directory.
          Only the command's own XDG directories are shared back from ~, and
          the current directory is mounted read-only.

            --net   allow network access (default: no network)
            -h, --help
          EOF
          }

          net=0
          while [ $# -gt 0 ]; do
            case "$1" in
              --net) net=1; shift ;;
              -h | --help) usage; exit 0 ;;
              --) shift; break ;;
              --*) printf 'sandbox: unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
              *) break ;;
            esac
          done

          if [ $# -eq 0 ]; then
            usage >&2
            exit 2
          fi
          if [ -z "''${HOME:-}" ]; then
            printf 'sandbox: HOME is not set\n' >&2
            exit 1
          fi

          cmd=$1
          shift
          bin=$(command -v -- "$cmd") || {
            printf 'sandbox: %s: command not found\n' "$cmd" >&2
            exit 127
          }
          bin=$(readlink -f -- "$bin")
          case "$bin" in
            /*) ;;
            *)
              printf 'sandbox: %s: not an executable path\n' "$cmd" >&2
              exit 126
              ;;
          esac
          name=$(basename -- "$cmd")

          bwrap=(
            --die-with-parent
            --unshare-all
            --clearenv
            --ro-bind /nix/store /nix/store
            --ro-bind /etc /etc
            --ro-bind /run/current-system/sw /run/current-system/sw
            --proc /proc
            --dev /dev
            --tmpfs /tmp
            --tmpfs "$HOME"
            --setenv HOME "$HOME"
            --setenv PATH "$PATH:/run/current-system/sw/bin"
            --setenv TMPDIR /tmp
            --setenv USER "$(id -un)"
            --setenv LOGNAME "$(id -un)"
          )

          if [ "$net" = 1 ]; then
            bwrap+=(--share-net)
          fi
          if [ -d /run/systemd/resolve ]; then
            bwrap+=(--ro-bind /run/systemd/resolve /run/systemd/resolve)
          fi
          for dir in .config .cache .local/share .local/state; do
            if [ -d "$HOME/$dir/$name" ]; then
              bwrap+=(--bind "$HOME/$dir/$name" "$HOME/$dir/$name")
            fi
          done
          if [ "$PWD" != "$HOME" ] && [ "$PWD" != / ] && [ -d "$PWD" ]; then
            bwrap+=(--ro-bind "$PWD" "$PWD" --chdir "$PWD")
          else
            bwrap+=(--chdir /)
          fi

          exec bwrap "''${bwrap[@]}" "$bin" "$@"
        '';
      };
    in
    {
      options.forte.sandbox = {
        enable = lib.mkEnableOption "bubblewrap sandbox command" // {
          default = true;
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = sandbox;
        };
      };

      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];
      };
    };
}
