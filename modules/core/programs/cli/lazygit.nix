{
  exo.mods.dev =
    { scheme, pkgs, ... }:
    {
      forte.lazygit = {
        enable = true;
        withWorktrunk = true;
        settings = with scheme; {
          git = {
            autoFetch = false;
            overrideGpg = true;
            diffRenderers = [
              {
                colorArg = "always";
                command = "hunk pager";
              }
              {
                colorArg = "always";
                command = "hunk pager --mode=split";
              }
              {
                command = ''delta --file-style "${base0E}" --features space-separated --dark --diff-highlight --true-color always --paging=never --line-numbers --hyperlinks --hyperlinks-file-link-format="lazygit-edit://{path}:{line}" --line-fill-method=ansi --navigate --keep-plus-minus-markers --commit-style="${base0B}"'';
              }
              {
                command = ''delta --side-by-side --file-style "${base0E}" --features space-separated --dark --diff-highlight --true-color always --paging=never --line-numbers --hyperlinks --hyperlinks-file-link-format="lazygit-edit://{path}:{line}" --line-fill-method=ansi --navigate --keep-plus-minus-markers --commit-style="${base0B}"'';
              }
            ];
            update = {
              days = 365;
              method = "never";
            };
          };

          disableStartupPopups = true;

          gui = {
            showCommandLog = false;
            border = "single";
            expandFocusedSidePanel = true;
            expandedSidePanelWeight = 2;
            filterMode = "fuzzy";
            showFileTree = true;
            showBranchCommitHash = true;
            branchLogGraph = "style";
            showBottomLine = false;
            showNumstatInFilesView = true;
            showPanelJumps = false;
            showRandomTip = false;
            sidePanelWidth = 0.25;
            sidePanels = [
              [
                "files"
                "worktrees"
                "submodules"
              ]
              [
                "branches"
                "remotes"
                "tags"
              ]
              [
                "commits"
                "reflog"
                "stash"
              ]
            ];
            theme = {
              authorColors = {
                "*" = base16;
              };
              activeBorderColor = [ base0D ];
              inactiveBorderColor = [ base03 ];
              cherryPickedCommitBgColor = [ base02 ];
              cherryPickedCommitFgColor = [ base0D ];
              defaultFgColor = [ base05 ];
              optionsTextColor = [ base04 ];
              searchingActiveBorderColor = [ base0A ];
              selectedLineBgColor = [ base02 ];
              selectedLineFgColor = [
                "bold"
              ];
              unstagedChangesColor = [ base08 ];
            };
          };

          keybinding.universal = {
            jumpToBlock = [
              "1"
              "2"
              "3"
            ];
            focusMainView = "4";
          };
          promptToReturnFromSubprocess = false;
        };
      };
      hj.xdg.config.files = {
        "hunk/config.toml" = {
          generator = (pkgs.formats.toml { }).generate "config.toml";
          value.transparent_background = true;
        };
      };
    };
  exo.skeleton =
    {
      pkgs,
      config,
      lib,
      wrapPackage,
      constants,
      ...
    }:
    let
      cfg = config.forte.lazygit;
    in
    {
      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          hj.packages = [
            cfg.package
            pkgs.gh
            pkgs.hunk
            pkgs.tuicr
            pkgs.delta
          ];
          hj.environment.sessionVariables = {
            GIT_PAGER = "hunk pager";
          };
          forte.persist.home.directories = [
            ".local/state/lazygit"
            ".config/gh"
          ];
          programs.fish.shellFunctions.lg.body = # fish
            ''
              set -x LAZYGIT_NEW_DIR_FILE ${config.hj.xdg.config.directory}/lazygit/newdir
              command ${lib.getExe cfg.package} $argv
              if test -f $LAZYGIT_NEW_DIR_FILE
                cd (cat $LAZYGIT_NEW_DIR_FILE)
                rm -f $LAZYGIT_NEW_DIR_FILE
              end
            '';
        })
        (lib.mkIf (cfg.enable && cfg.withWorktrunk) {
          hj.packages = [ cfg.worktrunkPackage ];
          programs.fish.interactiveShellInit = "${lib.getExe cfg.worktrunkPackage} config shell init fish | source ";
        })
      ];
      options.forte.lazygit = {
        enable = lib.mkEnableOption "lazygit";
        withWorktrunk = lib.mkEnableOption "worktrunk integration";
        settings = lib.mkOption {
          default = { };
          inherit (pkgs.formats.yaml { }) type;
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = wrapPackage {
            package = pkgs.lazygit;
            files."configuration/lazygit.yml" = wrapPackage.yaml cfg.settings;
            env.LG_CONFIG_FILE = "${wrapPackage.out}/configuration/lazygit.yml";
          };
        };
        worktrunkPackage = lib.mkOption {
          type = lib.types.package;
          default = wrapPackage {
            package = pkgs.worktrunk;
            env.WORKTRUNK_CONFIG_PATH = "${wrapPackage.out}/configuration/config.toml";
            files."configuration/config.toml" = wrapPackage.toml {
              skip-shell-integration-prompt = true;
              skip-commit-generation-prompt = true;
              switch.picker.pager = "delta --paging=never --width=$COLUMNS --dark --true-color=never";
              worktree-path = "${constants.homedir}/Development/agentic-coding/worktrees/{{ repo }}-wt/{{ branch | sanitize }}";
              merge = {
                squash = false;
                commit = false;
                rebase = true;
                remove = true;
                verify = true;
                ff = true;
              };
            };
          };
        };
      };
    };
}
