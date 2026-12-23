{ config, ... }:
{
  tack.inputs = {
    nixvim = {
      url = "gh:nix-community/nixvim";
      group = "nitovim";
    };
    neovim = {
      url = "gh:nix-community/neovim-nightly-overlay";
      group = "nitovim";
    };
  };
  exo.mods.neovim = {
    forte.neovim.enable = true;
    forte.persist = {
      home.directories = [
        ".local/share/nvim" # data directory
        ".local/state/nvim" # persistent session info
        ".supermaven"
        ".local/share/supermaven"
        ".local/share/firenvim"
      ];
    };
  };
  perSystem =
    {
      inputs,
      packages',
      pkgs,
      self',
      ...
    }:
    {
      remotePackages = { inherit (packages') nib neovim; };

      packages.nitovim =
        (inputs.nixvim.lib.evalNixvim {
          extraSpecialArgs = {
            inherit inputs packages' self';
            inherit (inputs.nixvim.lib.nixvim) mkRaw;
          };
          modules = with config.neovim; [
            core
            mods
            visual
            {
              package = self'.packages.neovim;
              nixpkgs = { inherit pkgs; };
              nito.theme = "dark";
              withPython3 = true;
              withRuby = false;
              withNodeJs = false;
              withPerl = false;
              version.enableNixpkgsReleaseCheck = false;
            }
          ];
        }).config.build.package;
    };
  exo.skeleton =
    {
      lib,
      self',
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.forte.neovim;
      nvimFindScript =
        pkgs.writeText "nvim-find.lua" # lua
          ''
            local target = vim.uv.fs_realpath(arg[1]) or vim.fn.fnamemodify(arg[1], ":p")
            local line = tonumber(arg[2]) or 0
            local pos = line > 0 and { line, 0 } or nil

            for _, socket in ipairs(vim.fn.serverlist({ peer = true })) do
              if socket ~= vim.v.servername then
                local ok, chan = pcall(vim.fn.sockconnect, "pipe", socket, { rpc = true })
                if ok and chan > 0 then
                  local req_ok, result = pcall(
                    vim.rpcrequest, chan, "nvim_exec_lua",
                    "return _G.nvim_focus_file(...)", { target, pos, true }
                  )
                  pcall(vim.fn.chanclose, chan)
                  if req_ok and type(result) == "table" and result.found
                    and (result.kitty_id or result.herdr_pane_id) then
                    if result.herdr_pane_id then
                      io.write("herdr:" .. result.herdr_pane_id)
                    else
                      io.write("kitty:" .. result.kitty_id)
                    end
                    os.exit(0)
                  end
                end
              end
            end
            os.exit(1)
          '';

      nvimFocus = pkgs.writeShellApplication {
        name = "nvim-focus";
        runtimeInputs = [ pkgs.kitty ];
        text = ''
          file=""
          line=0
          for arg in "$@"; do
            case $arg in
              +[0-9]*) line=''${arg#+} ;;
              -*) ;;
              *) file=$arg ;;
            esac
          done

          if [ -n "$file" ] && [ -f "$file" ]; then
            result=$(${lib.getExe cfg.package} -l ${nvimFindScript} "$file" "$line" 2>/dev/null) || result=""
            case "$result" in
              herdr:*) exit 0 ;;
              kitty:*)
                if kitty @ focus-window -m "id:''${result#kitty:}" >/dev/null 2>&1; then
                  exit 0
                fi
                ;;
            esac
          fi

          exec ${lib.getExe cfg.package} "$@"
        '';
      };
    in
    {
      config = lib.mkIf cfg.enable {
        hj.packages = [
          cfg.package
          nvimFocus
        ];
        environment.sessionVariables = {
          EDITOR = "nvim-focus";
          VISUAL = "nvim-focus";
        };
        forte.kitty.settings = {
          allow_remote_control = "password";
          # Passwordless requests may only focus a window, open a new one, or close one.
          remote_control_password = "\"\" focus-window launch close-window ls";
          listen_on = "unix:/tmp/kitty";
        };
        forte.lazygit.settings = {
          os =
            let
              lazygitEdit = pkgs.writeShellApplication {
                name = "lazygit-edit";
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.kitty
                  pkgs.jq
                  pkgs.herdr
                ];
                text = ''
                  file=$(realpath -m -- "$1")
                  line=''${2:-0}
                  args=("$file")
                  if [ "$line" -gt 0 ]; then
                    args=("+$line" "$file")
                  fi

                  close_lazygit_term() {
                    if [ -n "''${NVIM:-}" ]; then
                      ${lib.getExe cfg.package} --server "$NVIM" --remote-send '<C-\><C-n><cmd>close<cr>' || true
                    fi
                  }

                  result=$(${lib.getExe cfg.package} -l ${nvimFindScript} "$file" "$line" 2>/dev/null) || result=""
                  case "$result" in
                    herdr:*)
                      close_lazygit_term
                      exit 0
                      ;;
                    kitty:*)
                      if kitty @ focus-window -m "id:''${result#kitty:}" >/dev/null 2>&1; then
                        close_lazygit_term
                        exit 0
                      fi
                      ;;
                  esac

                  if [ "''${HERDR_ENV:-}" = 1 ] && [ -n "''${HERDR_PANE_ID:-}" ]; then
                    nvim_cmd=$(printf '%q ' "${lib.getExe cfg.package}" "''${args[@]}")
                    new_pane=$(herdr pane split --current --direction right --cwd "$(dirname -- "$file")" --focus | jq -r '.result.pane.pane_id // empty') || new_pane=""
                    if [ -n "$new_pane" ] && herdr pane run "$new_pane" "$nvim_cmd"; then
                      exit 0
                    fi
                  fi

                  exec kitty -1 ${lib.getExe cfg.package} "''${args[@]}"
                '';
              };
            in
            {
              editInTerminal = true;
              edit = "${lib.getExe lazygitEdit} {{filename}}";
              editAtLine = "${lib.getExe lazygitEdit} {{filename}} {{line}}";
            };
        };
      };
      options.forte.neovim = {
        enable = lib.mkEnableOption "neovim";
        package = lib.mkOption {
          type = lib.types.package;
          default = self'.packages.nitovim;
          defaultText = "default package for neovim";
        };
      };
    };

  exo.mods.desktop =
    { config, lib, ... }:
    let
      cfg = config.forte.neovim;
      mimeType = [
        "text/english"
        "text/plain"
        "text/x-makefile"
        "text/x-c++hdr"
        "text/x-c++src"
        "text/x-chdr"
        "text/x-csrc"
        "text/x-java"
        "text/x-moc"
        "text/x-pascal"
        "text/x-tcl"
        "text/x-tex"
        "application/x-shellscript"
        "text/x-c"
        "text/x-c++"
      ];
    in
    {
      config = lib.mkIf cfg.enable {
        forte.xdg.desktopEntries = {
          "nvim" = {
            name = "Neovim";
            noDisplay = true;
            genericName = "Text Editor";
            comment = "Edit text files";
            exec = "nvim %F";
            terminal = true;
            type = "Application";
            icon = "nvim";
            startupNotify = false;
            inherit mimeType;
            settings = {
              TryExec = "nvim";
            };
          };
        };
        xdg.mime.defaultApplications =
          mimeType |> map (mime: lib.nameValuePair mime [ "nvim.desktop" ]) |> lib.listToAttrs;
      };
    };
}
