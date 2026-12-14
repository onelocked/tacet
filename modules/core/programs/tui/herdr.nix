{
  tack.inputs.herdr.url = "gh:onelocked/herdr";
  exo.mods.dev =
    {
      config,
      lib,
      constants,
      ...
    }:
    {
      forte.herdr = {
        enable = true;
        settings = {
          onboarding = false;
          terminal.new_cwd = "follow";
          worktrees.directory = "${constants.homedir}/Development/agentic-coding/worktrees";
          theme.name = "terminal";
          ui.pane_equalize_on_split = true;
          ui.confirm_close = true;
          ui.status_indicators = "symbols";
          ui.inactive_pane_border_color = "#362D40";
          ui.toast.delivery = "system";
          keys = {
            prefix = "ctrl+b";
            next_agent = "prefix+a";
            previous_agent = "prefix+shift+a";
            focus_pane_left = [
              "prefix+h"
              "ctrl+alt+h"
            ];
            focus_pane_down = [
              "prefix+j"
              "ctrl+alt+j"
            ];
            focus_pane_up = [
              "prefix+k"
              "ctrl+alt+k"
            ];
            focus_pane_right = [
              "prefix+l"
              "ctrl+alt+l"
            ];
            swap_pane_left = "prefix+shift+h";
            swap_pane_right = "prefix+shift+l";
            split_vertical = "prefix+v";
            detach = "prefix+q";
            close_pane = "prefix+x";
            command = [
              {
                key = "prefix+d";
                type = "shell";
                description = "hunk diff --watch in right pane";
                command = lib.getExe config.forte.herdr.hunkDiffPackage;
              }
              {
                key = "prefix+shift+m";
                type = "shell";
                description = "move pane to new workspace";
                command = ''''${HERDR_BIN_PATH:-herdr} pane move --new-workspace --focus "$HERDR_ACTIVE_PANE_ID" '';
              }
            ];
          };
        };
      };
    };

  exo.skeleton =
    {
      pkgs,
      lib,
      config,
      wrapPackage,
      packages',
      ...
    }:
    let
      cfg = config.forte.herdr;
      tomlFormat = pkgs.formats.toml { };
    in
    {
      options.forte.herdr = {
        enable = lib.mkEnableOption "herdr";
        settings = lib.mkOption {
          inherit (tomlFormat) type;
          default = { };
        };
        hunkDiffPackage = lib.mkOption {
          type = lib.types.package;
          default = pkgs.writeShellApplication {
            name = "herdr-hunk-diff";
            runtimeInputs = [ pkgs.jq ];
            text = ''
              herdr_bin="''${HERDR_BIN_PATH:-herdr}"
              cwd="''${HERDR_ACTIVE_PANE_CWD:-$PWD}"
              args=(pane split --direction right --cwd "$cwd" --focus)
              if [ -n "''${HERDR_ACTIVE_PANE_ID:-}" ]; then
                args+=(--pane "$HERDR_ACTIVE_PANE_ID")
              fi
              new_pane=$("$herdr_bin" "''${args[@]}" | jq -r '.result.pane.pane_id // empty')
              [ -n "$new_pane" ] || exit 1
              "$herdr_bin" pane run "$new_pane" "${lib.getExe pkgs.hunk} diff --watch"
            '';
          };
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = wrapPackage {
            package = packages'.herdr;
            extraPkgs = [ pkgs.libnotify ];
            runShell = [
              ''
                [ "$#" -eq 0 ] && command -v hyprctl >/dev/null 2>&1 && hyprctl eval '
                  local win = hl.get_active_window()
                  if win and win.class == "kitty" then
                    hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 1, action = "set", window = win }))
                    hl.dispatch(hl.dsp.layout("fit active"))
                  end
                ' >/dev/null 2>&1 || true
              ''
            ];
            files.configuration."config.toml" = wrapPackage.toml cfg.settings;
            env.HERDR_CONFIG_PATH = "${wrapPackage.out}/configuration/config.toml";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        hj.packages = [
          cfg.package
          cfg.hunkDiffPackage
        ];
        forte.persist.home.directories = [ ".config/herdr" ];
      };
    };
  perSystem = { packages', ... }: {
    remotePackages.herdr = packages'.herdr;
  };
}
