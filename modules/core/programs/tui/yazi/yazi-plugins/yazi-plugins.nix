{
  tack.inputs =
    {
      fuzzy-search = "gh:onelocked/fuzzy-search.yazi";
      confirm-dialog = "gh:onelocked/confirm-dialog.yazi";
      no-header-prompt = "gh:onelocked/no-header-prompt.yazi";
      yazbar = "gh:onelocked/yazbar.yazi";
      yazi-plugins = "gh:yazi-rs/plugins";
    }
    |> builtins.mapAttrs (
      _: v:
      {
        type = "fetch";
        group = "sxyazi";
      }
      // (if builtins.isString v then { url = v; } else v)
    );

  exo.mods.dev =
    {
      pkgs,
      lib,
      scheme,
      inputs,
      ...
    }:
    {
      forte.yazi = {
        plugins =
          lib.genAttrs
            [
              "fuzzy-search"
              "yazbar"
              "no-header-prompt"
              "confirm-dialog"
            ]
            (
              name:
              pkgs.yaziPlugins.mkYaziPlugin {
                pname = name;
                version = "git";
                src = inputs.${name};
              }
            )
          //
            lib.genAttrs
              [
                "full-border"
                "toggle-pane"
                "piper"
                "chmod"
                "git"
                "compress"
              ]
              (
                name:
                pkgs.yaziPlugins.mkYaziPlugin {
                  pname = name;
                  version = inputs._meta.yazi-plugins.rev;
                  src = "${inputs.yazi-plugins}/${name}.yazi";
                  postPatch =
                    lib.optionalString (name == "compress") # bash
                      ''
                        substituteInPlace form.lua \
                          --replace-fail ':set("rounded")' ':set("plain")'
                      '';
                }
              );

        settings.plugin =
          let
            piper = "piper -- CLICOLOR_FORCE=1 ${lib.getExe pkgs.glow} -w=$w -s=dracula -- $1";
            mk = url: run: { inherit url run; };
            mkFetcher = group: url: run: { inherit group url run; };
          in
          {
            prepend_previewers = [ (mk "*.md" piper) ];
            prepend_preloaders = [ (mk "*.md" piper) ];
            prepend_fetchers = [
              (mkFetcher "simple-tag" "*" "simple-tag")
              (mkFetcher "simple-tag" "*/" "simple-tag")
              (mkFetcher "git" "*" "git")
              (mkFetcher "git" "*/" "git")
            ];
            append_previewers = [
              (mk "*" ''piper -- ${lib.getExe pkgs.hexyl} --border=none --terminal-width=$w "$1"'')
            ];
          };

        keymap = {
          mgr.prepend_keymap =
            let
              mkKeymap = on: run: desc: { inherit on run desc; };
            in
            [
              (mkKeymap [ "<Enter>" ] "plugin confirm-dialog" "Safe open in chooser mode")
              (mkKeymap [ "t" "s" ] "plugin toggle-pane min-parent" "Show or hide the parent pane")
              (mkKeymap [ "z" ] "plugin fuzzy-search -- fd --TL=3" "Fuzzy Find Files")
              (mkKeymap [ "<S-s>" ] "plugin fuzzy-search -- rg --TL=3" "Ripgrep Search")
              (mkKeymap [ "<S-z>" ] "plugin fuzzy-search -- zoxide --TL=3" "Zoxide Search")
              (mkKeymap [ "c" "m" ] "plugin chmod" "chmod on files")
              (mkKeymap [ "C" ] "plugin compress" "Compress files")
            ];
        };
      };
      forte.yazi.initLua =
        with scheme; # lua
        ''
          require("no-header-prompt"):setup()
          require("full-border"):setup {
            set = "plain",
          }
          require("git"):setup {
              -- Order of status signs showing in the linemode
            order = 1500,
          }
          require("yazbar"):setup({
            color = "${base0D}",               -- blue (active/primary)
            secondary_color = "${base02}",     -- selection background
            default_files_color = "${base04}", -- dark foreground (inactive)
            selected_files_color = "${base05}",-- default foreground
            yanked_files_color = "${base0B}",  -- green
            cut_files_color = "${base08}",     -- red

            separator_style = "liney", -- "angly" | "curvy" | "liney" | "empty"

            select_symbol = "",
            yank_symbol = "󰆐",

            permissions_style = "octal", -- can be either "octal" or "rwx"

            filename_max_length = 24, -- truncate when filename > 24
            filename_truncate_length = 6, -- leave 6 chars on both sides
            filename_truncate_separator = "..."
          })
        '';
    };
}
