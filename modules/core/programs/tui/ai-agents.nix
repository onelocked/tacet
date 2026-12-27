{
  exo.mods.agents =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.forte.ai-agents;

      mkSandbox =
        {
          name,
          pkg,
          stateDirs,
          extraPkgs ? [ ],
        }:
        let
          mkWrapper =
            wrapperName: gui:
            let
              guiSetup =
                lib.optionalString gui # bash
                  ''
                    if [ -n "''${XDG_RUNTIME_DIR:-}" ] && [ -d "''${XDG_RUNTIME_DIR:-}" ]; then
                      runtime_args+=(
                        --bind "$XDG_RUNTIME_DIR" "$XDG_RUNTIME_DIR"
                        --setenv XDG_RUNTIME_DIR "$XDG_RUNTIME_DIR"
                      )
                      if [ -n "''${WAYLAND_DISPLAY:-}" ]; then
                        runtime_args+=(--setenv WAYLAND_DISPLAY "$WAYLAND_DISPLAY")
                      fi
                      if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
                        runtime_args+=(--setenv HYPRLAND_INSTANCE_SIGNATURE "$HYPRLAND_INSTANCE_SIGNATURE")
                      fi
                      if [ -n "''${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
                        runtime_args+=(--setenv DBUS_SESSION_BUS_ADDRESS "$DBUS_SESSION_BUS_ADDRESS")
                      fi
                    fi
                    if [ -d /dev/dri ]; then
                      runtime_args+=(--dev-bind /dev/dri /dev/dri)
                    fi
                    if [ -d /run/opengl-driver ]; then
                      runtime_args+=(--ro-bind /run/opengl-driver /run/opengl-driver)
                    fi
                  '';
            in
            pkgs.writeShellScriptBin wrapperName ''
              set -eu
              workdir="$HOME/Development/agentic-coding"
              mkdir -p "/tmp/ai-agent/${wrapperName}"
              ${lib.concatMapStringsSep "\n  " (d: ''mkdir -p "$HOME/${d}"'') stateDirs}

              case "$PWD/" in
                "$workdir"/*) cwd="$PWD" ;;
                "$HOME/NixOS"/*) cwd="$PWD" ;;
                *) cwd="$workdir" ;;
              esac

              runtime_args=()
              ${guiSetup}
              if [ -S /nix/var/nix/daemon-socket/socket ]; then
                runtime_args+=(
                  --bind /nix/var/nix/daemon-socket/socket /nix/var/nix/daemon-socket/socket
                  --setenv NIX_REMOTE "unix:///nix/var/nix/daemon-socket/socket"
                )
              fi

              if [ -d "$HOME/NixOS" ]; then
                runtime_args+=(--bind "$HOME/NixOS" "$HOME/NixOS")
              fi

              exec ${pkgs.bubblewrap}/bin/bwrap \
                --die-with-parent \
                --unshare-all --share-net \
                --clearenv \
                --ro-bind /nix/store /nix/store \
                --ro-bind /etc /etc \
                --ro-bind /run/systemd/resolve /run/systemd/resolve \
                --ro-bind /run/current-system/sw /run/current-system/sw \
                --proc /proc --dev /dev \
                --bind "/tmp/ai-agent/${wrapperName}" /tmp \
                ${lib.concatMapStringsSep "\n    " (d: ''--bind "$HOME/${d}" "$HOME/${d}" \'') stateDirs}
                --bind "$workdir" "$workdir" \
                --setenv HOME "$HOME" \
                --setenv PATH "/etc/profiles/per-user/$(id -un)/bin:/run/current-system/sw/bin${
                  lib.optionalString (extraPkgs != [ ]) ":${lib.makeBinPath extraPkgs}"
                }" \
                --setenv TERM "$TERM" \
                --setenv TMPDIR /tmp \
                "''${runtime_args[@]}" \
                --chdir "$cwd" \
                ${lib.getExe pkg} "$@"
            '';
        in
        pkgs.symlinkJoin {
          name = "${name}-sandbox";
          paths = [
            (mkWrapper name false)
            (mkWrapper "${name}-less" true)
          ];
        };
    in
    {
      options.forte.ai-agents = {
        omp = {
          enable = lib.mkEnableOption "oh-my-pi";
          package = lib.mkOption {
            type = lib.types.package;
            default = mkSandbox {
              name = "omp";
              pkg = pkgs.omp;
              stateDirs = [ ".omp" ];
              extraPkgs = [ pkgs.python3 ];
            };
          };
        };
        opencode = {
          enable = lib.mkEnableOption "opencode";
          package = lib.mkOption {
            type = lib.types.package;
            default = mkSandbox {
              name = "opencode";
              pkg = pkgs.opencode;
              stateDirs = [
                ".config/opencode"
                ".local/share/opencode"
                ".local/state/opencode"
                ".cache/opencode"
              ];
              extraPkgs = [ pkgs.python3 ];
            };
          };
        };
        pi = {
          enable = lib.mkEnableOption "pi coding agent";
          package = lib.mkOption {
            type = lib.types.package;
            default = mkSandbox {
              name = "pi";
              pkg = pkgs.pi-coding-agent;
              stateDirs = [ ".pi" ];
              extraPkgs = [ pkgs.python3 ];
            };
          };
        };
      };
      config = lib.mkMerge [
        (lib.mkIf cfg.omp.enable {
          hj.packages = [ cfg.omp.package ];
          forte.persist.home.directories = [ ".omp" ];
        })
        (lib.mkIf cfg.opencode.enable {
          hj.packages = [ cfg.opencode.package ];
          forte.persist.home.directories = [
            ".config/opencode"
            ".local/share/opencode"
            ".local/state/opencode"
            ".cache/opencode"
          ];
        })
        (lib.mkIf cfg.pi.enable {
          hj.packages = [ cfg.pi.package ];
          forte.persist.home.directories = [ ".pi" ];
        })
      ];
    };
}
