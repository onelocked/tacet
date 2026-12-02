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
        name: pkg: stateDirs:
        pkgs.writeShellScriptBin name ''
          set -eu
          workdir="$HOME/Development/agentic-coding"
          mkdir -p "/tmp/ai-agent/${name}"
          ${lib.concatMapStringsSep "\n  " (d: ''mkdir -p "$HOME/${d}"'') stateDirs}

          case "$PWD/" in
            "$workdir"/*) cwd="$PWD" ;;
            *) cwd="$workdir" ;;
          esac

          exec ${pkgs.bubblewrap}/bin/bwrap \
            --die-with-parent \
            --unshare-all --share-net \
            --clearenv \
            --ro-bind /nix/store /nix/store \
            --ro-bind /etc /etc \
            --ro-bind /run/systemd/resolve /run/systemd/resolve \
            --ro-bind /run/current-system/sw /run/current-system/sw \
            --proc /proc --dev /dev \
            --bind "/tmp/ai-agent/${name}" /tmp \
            ${lib.concatMapStringsSep "\n    " (d: ''--bind "$HOME/${d}" "$HOME/${d}" \'') stateDirs}
            --bind "$workdir" "$workdir" \
            --setenv HOME "$HOME" \
            --setenv PATH "/etc/profiles/per-user/$(id -un)/bin:/run/current-system/sw/bin" \
            --setenv TERM "$TERM" \
            --setenv TMPDIR /tmp \
            --chdir "$cwd" \
            ${lib.getExe pkg} "$@"
        '';
    in
    {
      options.forte.ai-agents = {
        omp = {
          enable = lib.mkEnableOption "oh-my-pi";
          package = lib.mkOption {
            type = lib.types.package;
            default = mkSandbox "omp" pkgs.omp [ ".omp" ];
          };
        };
        opencode = {
          enable = lib.mkEnableOption "opencode";
          package = lib.mkOption {
            type = lib.types.package;
            default = mkSandbox "opencode" pkgs.opencode [
              ".config/opencode"
              ".local/share/opencode"
              ".local/state/opencode"
              ".cache/opencode"
            ];
          };
        };
        pi = {
          enable = lib.mkEnableOption "pi coding agent";
          package = lib.mkOption {
            type = lib.types.package;
            default = mkSandbox "pi" pkgs.pi-coding-agent [ ".pi" ];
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
