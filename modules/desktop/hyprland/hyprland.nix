{
  tack.inputs = {
    hyprland = {
      url = "gh:hyprwm/Hyprland";
      group = "hypr";
    };
  };
  exo.mods.desktop = { config, ... }: {
    forte.hyprland = {
      enable = true;
      withUWSM = true;
      withHyprshutdown = true;
      withHyprpolkit = !config.forte.quickshell.enable;
    };
  };

  exo.skeleton =
    {
      lib,
      config,
      pkgs,
      self',
      constants,
      scheme,
      ...
    }:
    let
      cfg = config.forte.hyprland;
      argb = name: "0xFF${scheme.noHashtag.${name}}";
    in
    {
      config =
        lib.mkIf cfg.enable
        <| lib.mkMerge [
          {
            hj.packages = [ cfg.package ];
            forte.persist.home.directories = [ ".config/hypr" ];
            hj.xdg.config.files = lib.mkMerge [
              {
                "hypr/hyprland.lua".text =
                  cfg.lua
                  |> lib.filterAttrs (_: file: file.autoLoad)
                  |> builtins.attrNames
                  |> lib.partition (name: name == "settings")
                  |> (part: part.right ++ part.wrong)
                  |> map (name: ''require("${name}")'')
                  |> (
                    rs:
                    rs
                    ++ [
                      #lua
                      ''
                        if io.open("${config.hj.xdg.config.directory}/hypr/dynamic.lua", "r") then
                          require("dynamic")
                        end
                      ''
                    ]
                  )
                  |> builtins.concatStringsSep "\n";
              }
              (
                cfg.lua
                |> lib.mapAttrs' (
                  name: file:
                  lib.nameValuePair "hypr/${name}.lua" {
                    source = pkgs.writeTextFile {
                      name = "${name}.lua";
                      text = file.content;
                      checkPhase = ''
                        if ! ${pkgs.lua}/bin/luac -p "$out"; then
                          echo -e "\nLua Error: ${name} has incorrect syntax\n"
                          exit 1
                        fi
                      '';
                    };
                  }
                )
              )
              {
                # Needed for lua stub file
                "hypr/.luarc.json".text = # json
                  ''
                    {
                      "workspace": {
                        "library": [
                          "${cfg.package}/share/hypr/stubs"
                        ]
                      }
                    }
                  '';
                "hypr/xdph.conf".text = # kdl
                  ''
                    screencopy {
                        max_fps = 60
                        allow_token_by_default = true
                    }
                  '';

                "hypr/hyprtoolkit.conf".text = # hyprlang
                  ''
                    background       = ${argb "base00"}
                    base             = ${argb "base01"}
                    alternate_base   = ${argb "base02"}
                    text             = ${argb "base05"}
                    bright_text      = ${argb "base07"}
                    link_text        = ${argb "base0C"}
                    accent           = ${argb "base0D"}
                    accent_secondary = ${argb "base0C"}
                    rounding_large   = 0
                    rounding_small   = 0
                    font_family      = SF Pro
                    font_size        = 13
                  '';
              }
            ];
            services.graphical-desktop.enable = true;
            services.speechd.enable = lib.mkForce false;

            programs.xwayland.enable = true;

            systemd.user.settings.Manager.DefaultEnvironment =
              "PATH=/run/wrappers/bin:/etc/profiles/per-user/%u/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:$PATH";

            xdg.portal = {
              enable = true;
              extraPortals = [
                cfg.portalPackage
                pkgs.xdg-desktop-portal-gtk
              ]
              ++ lib.optionals (!config.forte.xdg.termfilechooser.enable) [
                pkgs.xdg-desktop-portal-gnome
              ];
              configPackages = lib.mkDefault [ cfg.package ];
              config.hyprland = {
                default = lib.mkForce [
                  "hyprland"
                  "gtk"
                ];
                "org.freedesktop.impl.portal.FileChooser" = lib.mkForce (
                  if config.forte.xdg.termfilechooser.enable then [ "termfilechooser" ] else [ "gnome" ]
                );
                "org.freedesktop.impl.portal.Secret" = lib.mkForce [ "gnome-keyring" ];
                "org.freedesktop.impl.portal.Chooser" = lib.mkForce [ "none" ];
                "org.freedesktop.impl.portal.AppChooser" = lib.mkForce [ "gtk" ];
                "org.freedesktop.impl.portal.OpenURI" = lib.mkForce [ "gtk" ];
                "org.freedesktop.impl.portal.Settings" = lib.mkForce [ "gtk" ];
              };
            };
            security.pam.services.login.enableGnomeKeyring = true;
            services.getty.autologinUser = constants.username;

            # Auto start wayland session on tty1 if no session exists
            programs.bash.loginShellInit = # bash
              ''
                if [[ -z "$DISPLAY" && -z "$WAYLAND_DISPLAY" && "$(tty)" == '/dev/tty1' ]]; then
                  ${
                    if cfg.withUWSM then
                      "exec uwsm start hyprland-uwsm.desktop"
                    else
                      "exec ${lib.getExe' cfg.package "start-hyprland"}"
                  }
                fi
              '';
          }
          # auto load the plugins
          (lib.mkIf (cfg.plugins != [ ]) {
            forte.hyprland.lua.plugin-start = # lua
              ''
                hl.on("hyprland.start", function()
                ${
                  cfg.plugins
                  |> lib.concatMapStrings (entry: ''
                    hl.dispatch(hl.dsp.exec_raw("${cfg.package}/bin/hyprctl plugin load ${
                      if lib.types.package.check entry then "${entry}/lib/lib${entry.pname}.so" else entry
                    }"))
                  '')
                }
                end)
              '';
          })
          (lib.mkIf (cfg.withUWSM) {
            forte.xdg.desktopEntries."uuctl".noDisplay = true;
            programs.uwsm.enable = true;
          })
          (lib.mkIf cfg.withHyprpolkit {
            hj.systemd.services.hyprpolkitagent = {
              description = "Hyprpolkitagent - Polkit authentication agent";
              wantedBy = [ "graphical-session.target" ];
              wants = [ "graphical-session.target" ];
              after = [ "graphical-session.target" ];
              serviceConfig = {
                Type = "simple";
                ExecStart = "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";
                Restart = "on-failure";
                RestartSec = 1;
                TimeoutStopSec = 10;
              };
            };
          })
          (lib.mkIf cfg.withHyprshutdown {
            environment.shellAliases = {
              shutdown = ''${lib.getExe pkgs.hyprshutdown} -t "Shutting down..." --post-cmd "shutdown -P 0"'';
              reboot = ''${lib.getExe pkgs.hyprshutdown} -t "Restarting..." --post-cmd "reboot"'';
            };
          })
          (lib.mkIf (cfg.withHypridle) {
            hj.packages = [ pkgs.hypridle ];
            hj.systemd.services.hypridle = {
              description = "Hypridle autostart";
              after = [ "graphical-session.target" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = {
                Type = "simple";
                ExecStart = "${lib.getExe pkgs.hypridle}";
                Restart = "on-failure";
                RestartSec = 1;
                TimeoutStopSec = 10;
              };
            };
            hj.xdg.config.files = {
              "hypr/hypridle.conf".text = # bash
                ''
                  general {
                      ignore_dbus_inhibit = false
                      ignore_systemd_inhibit = false
                      #lock the computer before sleeping
                      before_sleep_cmd = ${config.forte.quickshell.package}/bin/tuishell ipc call lock lock
                  }
                  listener {
                      timeout = 500
                      on-timeout = ${config.forte.quickshell.package}/bin/tuishell ipc call lock lock
                  }
                  listener {
                      timeout = 600 # 600 seconds = 10 minutes
                      on-timeout = ${config.forte.hyprland.package}/bin/hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })'  # Turn off the screen
                      on-resume = ${config.forte.hyprland.package}/bin/hyprctl dispatch 'hl.dsp.dpms({ action = "enable" })'  # Turn it on when waking up
                  }
                '';
            };
          })
        ];
      options.forte.hyprland = {
        enable = lib.mkEnableOption ''
          Hyprland, the dynamic tiling Wayland compositor that doesn't sacrifice on its looks.
          You can manually launch Hyprland by executing {command}`start-hyprland` on a TTY.
          A configuration file will be generated in {file}`~/.config/hypr/hyprland.conf`.
          See <https://wiki.hyprland.org> for more information'';

        package = lib.mkOption {
          type = lib.types.package;
          default = self'.packages.hyprland;
        };

        portalPackage = lib.mkOption {
          type = lib.types.package;
          default = self'.packages.xdg-desktop-portal-hyprland;
        };

        plugins = lib.mkOption {
          type = with lib.types; listOf (either package path);
          default = [ ];
          description = ''
            List of Hyprland plugins to use. Can either be packages or
            absolute plugin paths.
          '';
        };
        lua = lib.mkOption {
          type =
            with lib.types;
            attrsOf (
              coercedTo (either path lines)
                (content: {
                  inherit content;
                  autoLoad = true;
                })
                (submodule {
                  options = {
                    content = lib.mkOption {
                      type = either path lines;
                      description = ''
                        Lua file content, either as a multi-line string or a path to a .lua file.
                      '';
                    };
                    autoLoad = lib.mkOption {
                      type = bool;
                      default = true;
                      description = ''
                        Whether to generate a require() call for this file in hyprland.lua.
                        Set to false for helper modules imported by other Lua files.
                      '';
                    };
                  };
                })
            );
          default = { };
          description = ''
            Lua files written to $XDG_CONFIG_HOME/hypr.

            Attribute names become file names: dots become directory separators and
            .lua is appended if missing. For example, "lib.helpers" writes
            hypr/lib/helpers.lua and "settings" writes hypr/settings.lua.

            Files with autoLoad = true are require()'d in hyprland.lua in
            alphabetical order. Use numeric prefixes (e.g. "00-variables",
            "01-settings") to control load order.
          '';
        };

        withUWSM = lib.mkEnableOption "uwsm";
        withHyprpolkit = lib.mkEnableOption "hyprpolkit";
        withHyprshutdown = lib.mkEnableOption "hyprshutdown";
        withHypridle = lib.mkEnableOption "hypridle";
      };
    };
  perSystem =
    {
      packages',
      pkgs,
      self',
      ...
    }:
    {
      packages = {
        hyprland = packages'.hyprland.overrideAttrs (oldAttrs: {
          doCheck = false;
          patches = (oldAttrs.patches or [ ]) ++ [
            (pkgs.writeText "window-initial-focus" # cpp
              ''
                diff --git a/src/desktop/view/window/Window.cpp b/src/desktop/view/window/Window.cpp
                index 0599be3..00a2259 100644
                --- a/src/desktop/view/window/Window.cpp
                +++ b/src/desktop/view/window/Window.cpp
                @@ -880,6 +880,10 @@ void CWindow::requestClientFullscreen(const SClientFullscreenRequest& request) {
                         if (m_isMapped) {
                             if (request.fullscreen.value()) {
                                 static auto PCLIENTREQFSHANDLER = CConfigValue<Config::BOOL>("binds:client_requested_fs_uses_layout_handler");
                +                if (m_target->floating() && !(m_state & WINDOW_STATE_PINNED) && !DRAGTARGET && !m_ruleApplicator->static_.floating.has_value() &&
                +                    m_ruleApplicator->syncFullscreen().valueOrDefault() && *PCLIENTREQFSHANDLER &&
                +                    Fullscreen::controller()->tiledLayoutSupportsLayoutFS(m_workspace))
                +                    Config::Actions::floatWindow(Config::Actions::TOGGLE_ACTION_DISABLE, m_self.lock());
                                 // Keep ternery as `? nullopt : false` because the "layout allowed" means handler is not contrained, so let controller decide if there's an applicable layout handler
                                 Fullscreen::controller()->setFullscreenMode(m_self.lock(), std::nullopt, Fullscreen::FSMODE_FULLSCREEN,
                                                                             (*PCLIENTREQFSHANDLER) ? std::nullopt : std::optional<bool>(false));
                @@ -1443,6 +1447,13 @@ void CWindow::mapWindow() {

                     syncInitialWorkspaceToken(m_workspace);

                +    static auto PCLIENTREQFSHANDLER = CConfigValue<Config::BOOL>("binds:client_requested_fs_uses_layout_handler");
                +    if (requestedClientFSMode == Fullscreen::FSMODE_FULLSCREEN && !(m_state & WINDOW_STATE_PINNED) && !requestedFSState.has_value() &&
                +        !m_ruleApplicator->static_.floating.has_value() && !m_fullscreenPolicy->requestSuppression().fullscreen &&
                +        m_ruleApplicator->syncFullscreen().valueOrDefault() && *PCLIENTREQFSHANDLER &&
                +        Fullscreen::controller()->tiledLayoutSupportsLayoutFS(m_workspace))
                +        m_target->setFloatingInitial(false);
                +
                     m_swallowing->reserveCandidate();

                     // emit the IPC event before the layout might focus the window to avoid a focus event first
                @@ -1522,8 +1533,9 @@ void CWindow::mapWindow() {
                             Fullscreen::controller()->setFullscreenMode(Fullscreen::controller()->getFullscreenWindow(m_workspace), Fullscreen::FSMODE_NONE, std::nullopt);
                     }

                +    // A captured pointer must not block a new window's focus from moving to it.
                     if (!m_ruleApplicator->noFocus().valueOrDefault() && !(m_state & WINDOW_STATE_NO_INITIAL_FOCUS) && (!TRAITS.overrideRedirect || TRAITS.wantsFocus) && !workspaceSilent &&
                -        !monitorSilent && (!PFORCEFOCUS || PFORCEFOCUS == m_self.lock()) && !Input::mgr()->isConstrained()) {
                +        !monitorSilent && (!PFORCEFOCUS || PFORCEFOCUS == m_self.lock())) {

                         // don't steal pointer focus with X11 when buttons are held (e.g., during drags)
                         // if the incoming window is an OR
                diff --git a/src/fullscreen/FullscreenController.cpp b/src/fullscreen/FullscreenController.cpp
                index 593daa0..257a0d3 100644
                --- a/src/fullscreen/FullscreenController.cpp
                +++ b/src/fullscreen/FullscreenController.cpp
                @@ -152,6 +152,17 @@ bool CFullscreenController::layoutManagedFS(const PHLWINDOW window) {
                     return FS_HANDLER_NAME & FULLSCREEN_HANDLER_LAYOUT;
                 }

                +bool CFullscreenController::tiledLayoutSupportsLayoutFS(const PHLWORKSPACE workspace) {
                +    if (!workspace)
                +        return false;
                +
                +    const auto HANDLERS = getFsHandlersForWorkspace(workspace);
                +    if (!HANDLERS.TILED_FS_HANDLER)
                +        return false;
                +
                +    return HANDLERS.TILED_FS_HANDLER->getFullscreenHandlerName() & FULLSCREEN_HANDLER_LAYOUT;
                +}
                +
                 bool CFullscreenController::hasFullscreen(const PHLWORKSPACE workspace, const std::optional<bool> covering) {
                     if (!workspace)
                         return false;
                diff --git a/src/fullscreen/FullscreenController.hpp b/src/fullscreen/FullscreenController.hpp
                index 841eba2..2897e24 100644
                --- a/src/fullscreen/FullscreenController.hpp
                +++ b/src/fullscreen/FullscreenController.hpp
                @@ -29,6 +29,7 @@ namespace Fullscreen {
                         bool            isAllowedOverPresentedFullscreen(const PHLWINDOW window);

                         bool            layoutManagedFS(const PHLWINDOW window);
                +        bool            tiledLayoutSupportsLayoutFS(const PHLWORKSPACE workspace);

                         // Workspace

              ''
            )
            (pkgs.writeText "fix-scrolling-spawn" # cpp
              ''
                diff --git a/src/layout/algorithm/tiled/scrolling/ScrollTapeController.cpp b/src/layout/algorithm/tiled/scrolling/ScrollTapeController.cpp
                index a874cef..6d52fa4 100644
                --- a/src/layout/algorithm/tiled/scrolling/ScrollTapeController.cpp
                +++ b/src/layout/algorithm/tiled/scrolling/ScrollTapeController.cpp
                @@ -43,7 +43,7 @@ void CScrollTapeController::setOffset(double offset) {
                         m_offset = getScrollInhibitor().offsetWhenInhibited;
                         LOG(Log::DEBUG, "m_offset not set - scrolling inhibited");
                     } else
                -        m_offset = std::clamp<double>(offset, 0, std::numeric_limits<double>::max());
                +        m_offset = offset;
                 }

                 void CScrollTapeController::adjustOffset(double delta) {
              ''
            )
            (pkgs.writeText "virtual-keyboard.patch" # cpp
              ''
                diff --git a/src/devices/VirtualKeyboard.cpp b/src/devices/VirtualKeyboard.cpp
                index 21752cb..7bb4fcb 100644
                --- a/src/devices/VirtualKeyboard.cpp
                +++ b/src/devices/VirtualKeyboard.cpp
                @@ -26,7 +26,10 @@ CVirtualKeyboard::CVirtualKeyboard(SP<CVirtualKeyboardV1Resource> keeb_) : m_key
                         m_keyboardEvents.key.emit(event);
                     });
                     m_listeners.modifiers = keeb_->m_events.modifiers.listen([this](const SModifiersEvent& event) {
                -        updateModifiers(event.depressed, event.latched, event.locked, event.group);
                +        if (event.group != 0)
                +            m_clientControlsLayoutGroup = true;
                +
                +        updateModifiers(event.depressed, event.latched, event.locked, m_clientControlsLayoutGroup ? event.group : m_modifiersState.group);
                         m_keyboardEvents.modifiers.emit(SModifiersEvent{
                             .depressed = m_modifiersState.depressed,
                             .latched   = m_modifiersState.latched,
                diff --git a/src/devices/VirtualKeyboard.hpp b/src/devices/VirtualKeyboard.hpp
                index 93f92dd..984305a 100644
                --- a/src/devices/VirtualKeyboard.hpp
                +++ b/src/devices/VirtualKeyboard.hpp
                @@ -18,6 +18,8 @@ class CVirtualKeyboard : public IKeyboard {

                     WP<CVirtualKeyboardV1Resource> m_keyboard;

                +    bool m_clientControlsLayoutGroup = false;
                +
                     struct {
                         CHyprSignalListener destroy;
                         CHyprSignalListener key;
              ''
            )
            (pkgs.writeText "per-workspace-scrolling-width" # cpp
              ''
                diff --git a/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.cpp b/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.cpp
                index c2dd3a4..a778aab 100644
                --- a/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.cpp
                +++ b/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.cpp
                @@ -582,6 +582,23 @@ bool SScrollingData::visible(SP<SColumnData> c, bool full) {
                     return false;
                 }

                +static std::vector<float> parseColumnWidths(const std::string& dir) {
                +    auto          widthVec = std::vector<float>();
                +
                +    char sep = dir.find(',') != std::string::npos ? ',' : ' ';
                +    CConstVarList widths(dir, 0, sep);
                +    for (auto& w : widths) {
                +        if (w.empty())
                +            continue;
                +        try {
                +            widthVec.emplace_back(std::clamp(std::stof(std::string{w}), MIN_COLUMN_WIDTH, MAX_COLUMN_WIDTH));
                +        } catch (...) { LOG(Log::ERR, "scrolling: Failed to parse width {} as float", w); }
                +    }
                +    if (widthVec.empty())
                +        widthVec = {0.333, 0.5, 0.667, 1.0}; // default
                +    return widthVec;
                +}
                +
                 CScrollingAlgorithm::CScrollingAlgorithm() : m_scrollingFullscreenHandler(makeUnique<Fullscreen::ScrollingFullscreenHandler::CScrollingFullscreenHandler>(this)) {
                     static const auto PCONFWIDTHS    = CConfigValue<Config::STRING>("scrolling:explicit_column_widths");
                     static const auto PCONFDIRECTION = CConfigValue<Config::STRING>("scrolling:direction");
                @@ -589,21 +606,6 @@ CScrollingAlgorithm::CScrollingAlgorithm() : m_scrollingFullscreenHandler(makeUn
                     m_scrollingData       = makeShared<SScrollingData>(this);
                     m_scrollingData->self = m_scrollingData;

                -    // Helper to parse explicit_column_widths string
                -    auto parseColumnWidths = [](const std::string& dir) -> std::vector<float> {
                -        auto          widthVec = std::vector<float>();
                -
                -        CConstVarList widths(dir, 0, ',');
                -        for (auto& w : widths) {
                -            try {
                -                widthVec.emplace_back(std::clamp(std::stof(std::string{w}), MIN_COLUMN_WIDTH, MAX_COLUMN_WIDTH));
                -            } catch (...) { LOG(Log::ERR, "scrolling: Failed to parse width {} as float", w); }
                -        }
                -        if (widthVec.empty())
                -            widthVec = {0.333, 0.5, 0.667, 1.0}; // default
                -        return widthVec;
                -    };
                -
                     // Helper to parse direction string
                     auto parseDirection = [](const std::string& dir) -> eScrollDirection {
                         if (dir == "left")
                @@ -616,7 +618,7 @@ CScrollingAlgorithm::CScrollingAlgorithm() : m_scrollingFullscreenHandler(makeUn
                             return SCROLL_DIR_RIGHT; // default
                     };

                -    m_configCallback = Event::bus()->m_events.config.reloaded.listen([this, parseColumnWidths, parseDirection] {
                +    m_configCallback = Event::bus()->m_events.config.reloaded.listen([this, parseDirection] {
                         static const auto PCONFDIRECTION = CConfigValue<Config::STRING>("scrolling:direction");

                         m_config.configuredWidths.clear();
                @@ -1259,14 +1261,15 @@ Config::ErrorResult CScrollingAlgorithm::layoutMsg(const std::string_view& sv) {
                             if (ARGS[1] == "+conf") {
                                 auto col = TDATA->column.lock();
                                 if (col) {
                -                    for (size_t i = 0; i < m_config.configuredWidths.size(); ++i) {
                -                        if (m_config.configuredWidths[i] > col->getColumnWidth()) {
                -                            col->setColumnWidth(m_config.configuredWidths[i]);
                +                    auto dynamicWidths = getDynamicWidths();
                +                    for (size_t i = 0; i < dynamicWidths.size(); ++i) {
                +                        if (dynamicWidths[i] > col->getColumnWidth()) {
                +                            col->setColumnWidth(dynamicWidths[i]);
                                             break;
                                         }

                -                        if (i == m_config.configuredWidths.size() - 1)
                -                            col->setColumnWidth(m_config.configuredWidths[0]);
                +                        if (i == dynamicWidths.size() - 1)
                +                            col->setColumnWidth(dynamicWidths[0]);
                                     }
                                 }

                @@ -1274,14 +1277,15 @@ Config::ErrorResult CScrollingAlgorithm::layoutMsg(const std::string_view& sv) {
                             } else if (ARGS[1] == "-conf") {
                                 auto col = TDATA->column.lock();
                                 if (col) {
                -                    for (size_t i = m_config.configuredWidths.size() - 1;; --i) {
                -                        if (m_config.configuredWidths[i] < col->getColumnWidth()) {
                -                            col->setColumnWidth(m_config.configuredWidths[i]);
                +                    auto dynamicWidths = getDynamicWidths();
                +                    for (size_t i = dynamicWidths.size() - 1;; --i) {
                +                        if (dynamicWidths[i] < col->getColumnWidth()) {
                +                            col->setColumnWidth(dynamicWidths[i]);
                                             break;
                                         }

                                         if (i == 0) {
                -                            col->setColumnWidth(m_config.configuredWidths.back());
                +                            col->setColumnWidth(dynamicWidths.back());
                                             break;
                                         }
                                     }
                @@ -1966,6 +1970,15 @@ eScrollDirection CScrollingAlgorithm::getDynamicDirection() {
                         return SCROLL_DIR_RIGHT; // default
                 }

                +std::vector<float> CScrollingAlgorithm::getDynamicWidths() {
                +    const auto WORKSPACERULE = Config::workspaceRuleMgr()->getWorkspaceRuleFor(m_parent->space()->workspace());
                +    if (WORKSPACERULE && WORKSPACERULE->m_layoutopts.contains("explicit_column_widths")) {
                +        return parseColumnWidths(WORKSPACERULE->m_layoutopts.at("explicit_column_widths"));
                +    }
                +
                +    return m_config.configuredWidths;
                +}
                +
                 CBox CScrollingAlgorithm::usableArea() const {
                     if (!m_parent || !m_parent->space())
                         return {};
                diff --git a/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.hpp b/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.hpp
                index 98a43be..4f1d31b 100644
                --- a/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.hpp
                +++ b/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.hpp
                @@ -148,6 +148,7 @@ namespace Layout::Tiled {
                         } m_config;

                         eScrollDirection         getDynamicDirection();
                +        std::vector<float>       getDynamicWidths();

                         SP<SScrollingTargetData> findBestNeighbor(SP<SScrollingTargetData> pCurrent, SP<SColumnData> pTargetCol);
                         SP<SScrollingTargetData> closestNode(const Vector2D& posGlobglobgabgalab);

              ''
            )
            (pkgs.writeText "exit-on-crash" # cpp
              ''
                diff --git a/start/src/main.cpp b/start/src/main.cpp
                --- a/start/src/main.cpp
                +++ b/start/src/main.cpp
                @@ -111,9 +111,8 @@ int main(int argc, const char** argv, const char** envp) {
                         g_instance.reset();

                         if (!RET) {
                -            g_logger->log(Hyprutils::CLI::LOG_ERR, "Hyprland exit not-cleanly, restarting");
                -            safeMode = true;
                -            continue;
                +            g_logger->log(Hyprutils::CLI::LOG_ERR, "Hyprland exit not-cleanly, exiting for session-manager restart");
                +            return 1;
                         }

                         g_logger->log(Hyprutils::CLI::LOG_DEBUG, "Hyprland exit cleanly.");
              ''
            )
          ];
        });
        xdg-desktop-portal-hyprland = packages'.hyprland.xdg-desktop-portal-hyprland.overrideAttrs {
          doCheck = false;
        };
      };
      remotePackages = {
        hyprland-bundle = pkgs.symlinkJoin {
          name = "hyprland-bundle";
          paths = [
            self'.packages.hyprland
            self'.packages.xdg-desktop-portal-hyprland
            self'.legacyPackages.scrolloverview
          ];
        };
      };
    };
}
