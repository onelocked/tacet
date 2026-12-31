{
  tack.inputs.herdr.url = "gh:onelocked/herdr";
  exo.mods.dev =
    {
      config,
      lib,
      constants,
      self',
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
              {
                key = "prefix+alt+p";
                type = "popup";
                description = "checkout GitHub PR in worktree";
                command = "PRR_WORKTREES_DIR=${lib.escapeShellArg (config.forte.herdr.settings.worktrees.directory or "")} ${self'.packages.herdr-prr}/bin/prr";
                width = "30%";
                height = "60%";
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
      self',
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
          self'.packages.herdr-prr
        ];
        forte.persist.home.directories = [ ".config/herdr" ];
        hj.environment.sessionVariables.PRR_WORKTREES_DIR =
          cfg.settings.worktrees.directory or "";
      };
    };
  perSystem =
    { pkgs, packages', ... }:
    {
      remotePackages.herdr = packages'.herdr;
      packages.herdr-prr = pkgs.writeShellApplication {
        name = "prr";
        runtimeInputs = with pkgs; [
          fzf
          gh
          git
          jq
        ];
        text = ''
          set -euo pipefail

          herdr_bin="''${HERDR_BIN_PATH:-herdr}"

          die() {
            printf 'prr: %s\n' "$*" >&2
            exit 1
          }

          if [[ "''${1:-}" == "-h" || "''${1:-}" == "--help" ]]; then
            cat <<'USAGE'
          Usage: prr [PR]

          Check out a GitHub pull request into a new worktree and open it in herdr with
          omp, lazygit, and a terminal pane.

          PR may be a number, URL, or branch name. With no PR, pick from open PRs.
          USAGE
            exit 0
          fi
          [[ $# -le 1 ]] || die "too many arguments"

          arg="''${1:-}"

          repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git repository"
          repo_root="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
          repo_name="$(basename "$repo_root")"

          wt_base="''${PRR_WORKTREES_DIR:-$HOME/.herdr/worktrees}"
          wt_base="''${wt_base/#\~/$HOME}"

          if [[ -z "$arg" ]]; then
            selection="$(
              cd "$repo_root"
              gh pr list --state open --limit 15 \
                --json number,title,author,headRefName \
                --jq '.[] | [.number, .title, .author.login, .headRefName] | @tsv' |
                awk -F'\t' '
                  BEGIN { green = "\033[32m"; dim = "\033[2m"; reset = "\033[0m" }
                  {
                    printf "%s#%-4s%s %s│%s %s %s@%s%s %s[%s]%s\t%s\n",
                      green, $1, reset, dim, reset, $2, dim, $3, reset, dim, $4, reset, $1
                  }
                ' |
                fzf --ansi --height=100% --layout=reverse --info=inline-right \
                  --delimiter=$'\t' --with-nth=1 \
                  --prompt ' PR Review: ➜ ' --pointer='▶' --separator='─' \
                  --scrollbar='│' --border='rounded' --padding='1,2' \
                  --header='ENTER: Checkout PR | CTRL-J/K: Move' \
                  --bind 'ctrl-j:down,ctrl-k:up'
            )" || exit 1
            arg="''${selection##*$'\t'}"
          fi
          [[ -n "$arg" ]] || exit 1

          if [[ "$arg" =~ ^[0-9]+$ ]]; then
            pr_num="$arg"
          else
            resolved="$(cd "$repo_root" && gh pr view "$arg" --json number,url --jq '[.number, .url] | @tsv')" ||
              die "could not resolve PR: $arg"
            pr_num="''${resolved%%$'\t'*}"
            pr_url="''${resolved#*$'\t'}"
            pr_slug="''${pr_url#https://github.com/}"
            pr_slug="''${pr_slug%%/pull/*}"
            current_slug="$(cd "$repo_root" && gh repo view --json nameWithOwner --jq .nameWithOwner)" ||
              die "could not determine the current GitHub repository"
            [[ "''${pr_slug,,}" == "''${current_slug,,}" ]] ||
              die "PR belongs to $pr_slug, but this checkout is $current_slug"
          fi

          wt_branch="pr-$pr_num"
          wt_path="$wt_base/$repo_name/$wt_branch"

          reused=0
          mkdir -p "$(dirname "$wt_path")"
          if [[ -e "$wt_path" ]]; then
            git -C "$wt_path" rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
              die "$wt_path exists but is not a git worktree"
            reused=1
          elif git -C "$repo_root" show-ref --verify --quiet "refs/heads/$wt_branch"; then
            git -C "$repo_root" worktree add "$wt_path" "$wt_branch" >/dev/null
            reused=1
          else
            (cd "$repo_root" && gh pr checkout "$pr_num" --branch "$wt_branch" --worktree "$wt_path" >/dev/null)
          fi

          if [[ "$reused" == 1 ]] && git -C "$wt_path" fetch --quiet origin "pull/$pr_num/head" &&
            ! git -C "$wt_path" merge-base --is-ancestor FETCH_HEAD HEAD; then
            note="PR #$pr_num changed upstream; $wt_branch was left as-is"
            printf '%s\n' "$note" >&2
            "$herdr_bin" notification show "PR #$pr_num has new commits" --body "$note" >/dev/null 2>&1 || true
          fi

          open_out="$("$herdr_bin" worktree open --path "$wt_path" --focus)"
          ws_id="$(jq -r '.result.workspace.workspace_id // empty' <<<"$open_out")"
          [[ -n "$ws_id" ]] || die "could not open herdr workspace: $open_out"
          "$herdr_bin" workspace focus "$ws_id" >/dev/null

          if [[ "$(jq -r '.result.already_open // false' <<<"$open_out")" == "true" ]]; then
            printf 'opened %s (%s) in %s\n' "$wt_branch" "$wt_path" "$ws_id"
            exit 0
          fi

          root_pane="$("$herdr_bin" pane list --workspace "$ws_id" | jq -r '.result.panes[0].pane_id // empty')"
          [[ -n "$root_pane" ]] || die "could not find the workspace root pane"

          split_pane() {
            local pane
            pane="$("$herdr_bin" pane split --pane "$1" --direction right --cwd "$wt_path" --no-focus |
              jq -r '.result.pane.pane_id // empty')"
            [[ -n "$pane" ]] || die "could not split pane"
            printf '%s' "$pane"
          }
          lazygit_pane="$(split_pane "$root_pane")"
          split_pane "$lazygit_pane" >/dev/null

          repo_slug="''${repo_name,,}"
          repo_slug="''${repo_slug//[^a-z0-9_-]/_}"
          agent_name="pr-$pr_num-''${repo_slug:0:18}"
          agent_name="''${agent_name:0:32}"

          if ! "$herdr_bin" agent start "$agent_name" --kind omp --pane "$root_pane" --timeout 30000 >/dev/null 2>&1; then
            "$herdr_bin" pane run "$root_pane" "omp"
            "$herdr_bin" agent wait "$root_pane" --timeout 30000 >/dev/null 2>&1 || true
          fi
          "$herdr_bin" pane send-text "$root_pane" "Orchestrate 3 sub-agents to review this PR."
          "$herdr_bin" pane run "$lazygit_pane" "lazygit"
          "$herdr_bin" workspace focus "$ws_id" >/dev/null

          printf 'opened %s (%s) in %s\n' "$wt_branch" "$wt_path" "$ws_id"
        '';
      };
    };
}
