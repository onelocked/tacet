{
  exo.mods.desktop =
    { scheme, ... }:
    {
      forte.kitty = {
        enable = true;
        settings = {
          wayland_enable_ime = false;

          sync_to_monitor = true;
          background_opacity = "0.93";
          remember_window_position = false;

          draw_minimal_borders = true;
          placement_strategy = "bottom";
          update_check_interval = "24";
          allow_hyperlinks = true;

          scrollback_lines = "10000";
          wheel_scroll_multiplier = "5.0";

          strip_trailing_spaces = "smart";
          hide_window_decorations = true;

          enable_audio_bell = false;
          visual_bell_duration = "0.0";
          repaint_delay = "10";

          confirm_os_window_close = "0";

          cursor_trail = "1";
          cursor_trail_decay = "0.1 0.2";
          custom_shaders = "cursor-trail-motion-blur";
          cursor_shape = "block";
          cursor_blink_interval = "0.5";
          cursor_stop_blinking_after = "15.0";
          enabled_layouts = "splits,stack";

          window_padding_width = "0 0 0 0";

          detect_urls = true;
          url_style = "curly";
          mouse_hide_wait = "-1";

          focus_follows_mouse = false;
          cursor_shape_unfocused = "hollow";

          # Tab bar
          tab_bar_edge = "bottom";
          tab_bar_style = "custom";
          tab_bar_align = "center";
          tab_bar_min_tabs = "2";

          tab_title_max_length = "1";
          tab_title_template = "{fmt.fg._313244}●";
          active_tab_title_template = "{fmt.fg._c5c0ff}{'' if layout_name == 'stack' else '●'}";

          active_tab_font_style = "normal";
          inactive_tab_font_style = "normal";

          window_border_width = "1.5pt";

        };
        keybindings = {

          "--when-focus-on cmdline:mdd ctrl+w>h" = "neighboring_window left";
          "--when-focus-on cmdline:mdd ctrl+w>j" = "neighboring_window bottom";
          "--when-focus-on cmdline:mdd ctrl+w>k" = "neighboring_window top";
          "--when-focus-on cmdline:mdd ctrl+w>l" = "neighboring_window right";
          "--when-focus-on cmdline:mdd ctrl+w>q" = "close_window";
        };
        mouseBindings = {
          "right press ungrabbed" = "combine : copy_to_clipboard : clear_selection";
          "left press ungrabbed" = "mouse_selection drag_or_normal_select";
        };
        fontConfig =
          let
            mapleFeatures = "+cv01 +cv04 +cv05 +cv06 +cv07 +cv08 +cv32 +cv34 +cv36 +cv37 +cv39 +cv40 +cv41 +cv66 +ss03 +ss04 +ss05 +ss06 +ss07 +ss08 +ss09 +ss10 +ss11 +zero";
          in
          {
            text_composition_strategy = "legacy";
            font_family = ''family="Maple Mono NF" style="ExtraBold"'';
            bold_font = ''family="Montserrat" style="Black"'';
            italic_font = ''family="Maple Mono NF" style="Bold Italic"'';
            bold_italic_font = ''family="Maple Mono NF" style="ExtraBold Italic"'';
            font_size = "10.5";
            disable_ligatures = "never";
            "font_features MapleMono-NF-Bold" = mapleFeatures;
            "font_features MapleMono-NF-ExtraBold" = mapleFeatures;
            "font_features MapleMono-NF-BoldItalic" = mapleFeatures;
            "font_features MapleMono-NF-ExtraBoldItalic" = mapleFeatures;
          };
        theme = with scheme; {
          # Normal colors (0–7)
          color0 = base00;
          color1 = base08;
          color2 = base0B;
          color3 = "#c99700";
          color4 = base0D;
          color5 = base0E;
          color6 = base0C;
          color7 = base05;

          # Bright colors
          color8 = base03;
          color9 = base12;
          color10 = base14;
          color11 = "#c99700";
          color12 = base16;
          color13 = base17;
          color14 = base15;
          color15 = base07;

          background = base00;
          foreground = base05;
          cursor = base0D;
          cursor_text_color = base00;
          cursor_trail_color = base0E;

          # Selection
          selection_background = base0D;
          selection_foreground = base02;

          # Borders
          active_border_color = base0D;
          inactive_border_color = base03;
          url_color = base0E;

          # Tabs
          active_tab_foreground = base0D;
          active_tab_background = base02;
          inactive_tab_foreground = base04;
          inactive_tab_background = base00;
        };
      };
    };
  exo.skeleton =
    {
      wrapPackage,
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.forte.kitty;
      inherit (lib)
        types
        mkOption
        literalExpression
        ;
      valueType =
        with types;
        oneOf [
          str
          bool
          int
          float
          (listOf (oneOf [
            str
            bool
            int
            float
          ]))
        ];
    in
    {
      config =
        lib.mkIf cfg.enable
        <| lib.mkMerge [
          {
            hj.packages = [ cfg.package ];
            xdg.terminal-exec.settings = {
              default = [ "kitty.desktop" ];
            };
            xdg.mime.defaultApplications =
              [
                "terminal"
                "x-terminal-emulator"
                "inode/directory"
              ]
              |> map (mime: lib.nameValuePair mime [ "kitty.desktop" ])
              |> lib.listToAttrs;

            programs.fish.interactiveShellInit =
              lib.mkIf cfg.shellIntegration.enableFishIntegration # fish
                ''
                  if set -q KITTY_INSTALLATION_DIR
                    set --global KITTY_SHELL_INTEGRATION "${cfg.shellIntegration.mode}"
                    source "$KITTY_INSTALLATION_DIR/shell-integration/fish/vendor_conf.d/kitty-shell-integration.fish"
                    set --prepend fish_complete_path "$KITTY_INSTALLATION_DIR/shell-integration/fish/vendor_completions.d"
                  end
                '';

            perUser.onelock = {
              forte.hyprland.lua = {
                window-rules = # lua
                  ''
                    hl.window_rule({
                      name             = "kitty",
                      match            = { class = "kitty" },
                      opacity          = "1 override 1 override",
                      fullscreen_state = "0 1",
                    })
                    hl.window_rule({
                      name  = "kitty-scroll",
                      match = { class = "kitty" },
                      scrolling_width = 0.333,
                    })
                  '';
                keybinds = lib.mkMerge [
                  (lib.mkIf config.forte.herdr.enable (
                    let
                      superT = pkgs.writeShellApplication {
                        name = "super-t";
                        runtimeInputs = [
                          pkgs.jq
                          config.forte.herdr.package
                          cfg.package
                        ];
                        text = ''
                          set -o pipefail
                          socket="$1"

                          launch_kitty() {
                            kitty @ --to "$socket" launch --type=os-window --cwd=current \
                              --source-window=state:focused || kitty -1
                          }

                          is_herdr_window() {
                            kitty @ --to "$socket" ls | jq -e '
                              [.[] | select(.is_focused)
                               | .tabs[] | .windows[]
                               | select(.is_focused)
                               | .foreground_processes[]?
                               | .cmdline[0] // empty
                               | select(test("(^|/)herdr$"))] | length > 0' >/dev/null
                          }

                          split_herdr() {
                            local info pane cwd
                            info=$(herdr pane current) || return 1
                            pane=$(jq -r '.result.pane.pane_id // empty' <<<"$info")
                            cwd=$(jq -r '.result.pane.foreground_cwd // .result.pane.cwd // empty' <<<"$info")
                            [ -n "$pane" ] || return 1
                            if [ -n "$cwd" ]; then
                              herdr pane split --pane "$pane" --direction right --cwd "$cwd" --focus
                            else
                              herdr pane split --pane "$pane" --direction right --focus
                            fi
                          }

                          if is_herdr_window; then
                            split_herdr || launch_kitty
                          else
                            launch_kitty
                          fi
                        '';
                      };
                      superQ = pkgs.writeShellApplication {
                        name = "super-q";
                        runtimeInputs = [
                          pkgs.jq
                          pkgs.libnotify
                          config.forte.herdr.package
                          cfg.package
                        ];
                        text = ''
                          set -o pipefail
                          socket="$1"

                          is_herdr_window() {
                            kitty @ --to "$socket" ls | jq -e '
                              [.[] | select(.is_focused)
                               | .tabs[] | .windows[]
                               | select(.is_focused)
                               | .foreground_processes[]?
                               | .cmdline[0] // empty
                               | select(test("(^|/)herdr$"))] | length > 0' >/dev/null
                          }

                          close_herdr_pane() {
                            local info pane ws count
                            info=$(herdr pane current) || return 1
                            pane=$(jq -r '.result.pane.pane_id // empty' <<<"$info")
                            ws=$(jq -r '.result.pane.workspace_id // empty' <<<"$info")
                            [ -n "$pane" ] && [ -n "$ws" ] || return 1
                            count=$(herdr pane list | jq --arg ws "$ws" '[.result.panes[] | select(.workspace_id == $ws)] | length') || return 1
                            if [ "$count" -le 1 ]; then
                              notify-send -u normal "herdr" "Last pane in workspace — not closing (prefix+x closes with confirmation)"
                              return 1
                            fi
                            herdr pane close "$pane"
                          }

                          close_kitty_window() {
                            local id
                            id=$(kitty @ --to "$socket" ls | jq -r '
                              [.[] | select(.is_focused)
                               | .tabs[] | .windows[]
                               | select(.is_focused)
                               | .id][0] // empty') || return 1
                            [ -n "$id" ] || return 1
                            kitty @ --to "$socket" close-window -m "id:$id"
                          }

                          if is_herdr_window; then
                            close_herdr_pane
                          else
                            close_kitty_window
                          fi
                        '';
                      };
                      superFocus = pkgs.writeShellApplication {
                        name = "super-focus";
                        runtimeInputs = [
                          pkgs.jq
                          pkgs.coreutils
                          pkgs.gnused
                          config.forte.herdr.package
                          config.forte.hyprland.package
                          cfg.package
                        ];
                        text = ''
                          set -o pipefail
                          socket="$1"
                          dir="$2"
                          mode="''${3:-focus}"

                          case "$dir" in
                            left|right|up|down) ;;
                            *) exit 1 ;;
                          esac
                          case "$mode" in
                            focus|swap) ;;
                            *) exit 1 ;;
                          esac

                          is_herdr_window() {
                            kitty @ --to "$socket" ls | jq -e '
                              [.[] | select(.is_focused)
                               | .tabs[] | .windows[]
                               | select(.is_focused)
                               | .foreground_processes[]?
                               | .cmdline[0] // empty
                               | select(test("(^|/)herdr$"))] | length > 0' >/dev/null
                          }

                          hypr_focus() {
                            local expr his
                            case "$mode:$dir" in
                              swap:left) expr='hl.dispatch(hl.dsp.layout("swapcol l"))' ;;
                              swap:right) expr='hl.dispatch(hl.dsp.layout("swapcol r"))' ;;
                              *:left) expr='hl.dispatch(hl.dsp.layout("focus l"))' ;;
                              *:right) expr='hl.dispatch(hl.dsp.layout("focus r"))' ;;
                              *:up) expr='hl.dispatch(hl.dsp.focus({ direction = "up" }))' ;;
                              *:down) expr='hl.dispatch(hl.dsp.focus({ direction = "down" }))' ;;
                            esac
                            his="''${HYPRLAND_INSTANCE_SIGNATURE:-}"
                            if [ -z "$his" ]; then
                              his=$(hyprctl instances | sed -n 's/^instance \([^:]*\):.*/\1/p' | head -n 1)
                            fi
                            [ -n "$his" ] || return 1
                            HYPRLAND_INSTANCE_SIGNATURE="$his" hyprctl eval "$expr"
                          }

                          if is_herdr_window; then
                            neighbor=$(herdr pane neighbor --direction "$dir" 2>/dev/null | jq -r '.result.neighbor.neighbor_pane_id // empty') || neighbor=""
                            if [ -n "$neighbor" ]; then
                              if [ "$mode" = swap ]; then
                                herdr pane swap --direction "$dir" && exit 0
                              else
                                herdr pane focus --direction "$dir" && exit 0
                              fi
                            fi
                          fi

                          hypr_focus
                        '';
                      };
                    in
                    #lua
                    ''
                      hl.bind("SUPER + T", function()
                          local ws = hl.get_active_workspace()
                          if ws and ws.name == "3" then
                              local has_kitty = false
                              for _, win in ipairs(ws:get_windows()) do
                                  if win.class == "kitty" then
                                      has_kitty = true
                                      break
                                  end
                              end
                              if not has_kitty then
                                  hl.dispatch(hl.dsp.exec_raw("kitty -1 ${lib.getExe config.forte.herdr.package}"))
                                  return
                              end
                          end
                          local win = hl.get_active_window()
                          if not win or win.class ~= "kitty" then
                              hl.dispatch(hl.dsp.exec_raw("kitty -1"))
                              return
                          end
                          -- Hyprland has no KITTY_LISTEN_ON variable; pass the socket explicitly.
                          hl.dispatch(hl.dsp.exec_raw(
                              "${lib.getExe superT} ${cfg.settings.listen_on}-" .. win.pid
                          ))
                      end)

                      hl.bind("SUPER + Q", function()
                          local win = hl.get_active_window()
                          if not win then return end
                          if win.class ~= "kitty" then
                              hl.dispatch(hl.dsp.window.close())
                              return
                          end
                          hl.dispatch(hl.dsp.exec_raw(
                              "${lib.getExe superQ} ${cfg.settings.listen_on}-" .. win.pid
                          ))
                      end)

                      local function bind_focus(key, dir, fallback, mode)
                          hl.bind(key, function()
                              local win = hl.get_active_window()
                              if not win then return end
                              if win.class ~= "kitty" then
                                  fallback()
                                  return
                              end
                              hl.dispatch(hl.dsp.exec_raw(
                                  "${lib.getExe superFocus} ${cfg.settings.listen_on}-" .. win.pid .. " " .. dir .. " " .. (mode or "focus")
                              ))
                          end)
                      end
                      bind_focus("SUPER + h", "left", function() hl.dispatch(hl.dsp.layout("focus l")) end)
                      bind_focus("SUPER + l", "right", function() hl.dispatch(hl.dsp.layout("focus r")) end)
                      bind_focus("SUPER + k", "up", function() hl.dispatch(hl.dsp.focus({ direction = "up" })) end)
                      bind_focus("SUPER + j", "down", function() hl.dispatch(hl.dsp.focus({ direction = "down" })) end)
                      bind_focus("SUPER + SHIFT + h", "left", function() hl.dispatch(hl.dsp.layout("swapcol l")) end, "swap")
                      bind_focus("SUPER + SHIFT + l", "right", function() hl.dispatch(hl.dsp.layout("swapcol r")) end, "swap")
                    ''
                  ))
                  (lib.mkIf (!config.forte.herdr.enable) # lua
                    ''
                      hl.bind("SUPER + T", hl.dsp.exec_raw("kitty -1"))
                    ''
                  )
                ];
              };
            };

            perUser.pipi = {
              forte.hyprland.lua = {
                window-rules = # lua
                  ''
                    hl.window_rule({
                      name             = "kitty",
                      match            = { class = "kitty" },
                      opacity          = "1 override 1 override",
                      fullscreen_state = "0 1",
                    })
                    hl.window_rule({
                      name  = "kitty-scroll",
                      match = { class = "kitty" },
                      scrolling_width = 0.5,
                    })
                  '';
                keybinds = # lua
                  ''
                    hl.bind("SUPER + T", hl.dsp.exec_raw("kitty -1"))
                  '';
              };
            };
          }
          (lib.mkIf cfg.server.enable {
            hj.systemd.services.kitty-server = {
              description = "Kitty background instance";
              enableDefaultPath = false;
              after = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = {
                ExecStart = "${cfg.package}/bin/kitty --single-instance --start-as=hidden";
                Restart = "on-failure";
              };
            };
          })
        ];
      options.forte.kitty = {
        enable = lib.mkEnableOption "kitty";
        package = lib.mkOption {
          type = lib.types.package;
          default =
            let
              toKittyConfig = lib.concatMapAttrsStringSep "\n" (
                name: value:
                let
                  mkValue = v: v |> (if (lib.isBool v) then lib.boolToYesNo else toString);
                in
                if lib.isList value then
                  value |> lib.concatMapStringsSep "\n" (v: "${name} ${mkValue v}")
                else
                  "${name} ${mkValue value}"
              );
            in
            wrapPackage {
              package = pkgs.kitty;
              files.configuration = {
                "kitty.conf" = ''
                  # Settings
                  ${toKittyConfig cfg.settings}

                  # Theme
                  ${toKittyConfig cfg.theme}

                  # Font Config
                  ${toKittyConfig cfg.fontConfig}

                  # Keybindings
                  ${toKittyConfig cfg.keybindings}

                  # Mouse Bindings
                  ${toKittyConfig cfg.mouseBindings}

                  # Shell Integration
                  ${lib.optionalString (
                    cfg.shellIntegration.mode != null
                  ) "shell_integration ${cfg.shellIntegration.mode}"}

                  ${lib.optionalString (cfg.extraConfig != "") ''
                    #Extra config
                    ${cfg.extraConfig}
                  ''}
                '';
              };
              env.KITTY_CONFIG_DIRECTORY = "${wrapPackage.out}/configuration";
            };
        };
        server.enable = lib.mkEnableOption "kitty-server" // {
          default = true;
        };
        settings = mkOption {
          type = types.attrsOf valueType;
          default = { };
          example = literalExpression ''
            {
              scrollback_lines = 10000;
              enable_audio_bell = false;
              update_check_interval = 0;
            }
          '';
          description = ''
            Key/value pairs written into `kitty.conf`.
            See <https://sw.kovidgoyal.net/kitty/conf.html>.
          '';
        };
        theme = mkOption {
          type = types.attrsOf valueType;
          default = { };
          description = "Color scheme attributes for kitty, structurally merged into settings.";
          example = literalExpression ''
            {
              color0 = "#131316";
              background = "#131316";
            }
          '';
        };

        fontConfig = mkOption {
          type = types.attrsOf valueType;
          default = { };
          description = "Font configuration for kitty";
        };

        extraConfig = mkOption {
          default = "";
          type = types.lines;
          description = "Additional configuration to add to kitty.conf.";
        };

        keybindings = mkOption {
          type = types.attrsOf valueType;
          default = { };
          apply = lib.mapAttrs' (name: value: lib.nameValuePair ("map " + name) value);
          example = literalExpression ''
            {
              "ctrl+c" = "copy_or_interrupt";
              "ctrl+f>2" = "set_font_size 20";
            }
          '';
          description = "Mapping of keybindings to actions.";
        };

        mouseBindings = mkOption {
          type = types.attrsOf valueType;
          default = { };
          apply = lib.mapAttrs' (name: value: lib.nameValuePair ("mouse_map " + name) value);
          description = "Mapping of mouse bindings to actions.";
          example = literalExpression ''
            {
              "ctrl+left click" = "ungrabbed mouse_handle_click selection link prompt";
              "left click" = "ungrabbed no-op";
            };
          '';
        };

        shellIntegration = {
          mode = mkOption {
            type = types.nullOr types.str;
            default = "no-rc no-cursor";
            example = "no-cursor";
            apply = lib.mapNullable (
              o:
              let
                modes = lib.splitString " " o;
                filtered = lib.filter (m: m != "no-rc") modes;
              in
              lib.concatStringsSep " " ([ "no-rc" ] ++ filtered)
            );
            description = ''
              Set the mode of the shell integration. This accepts the same options
              as the `shell_integration` option of Kitty. Note that
              `no-rc` is always implied, unless this set to `null`.
            '';
          };
          enableFishIntegration = lib.mkEnableOption "fish integration" // {
            default = true;
          };
        };
      };
    };
}
