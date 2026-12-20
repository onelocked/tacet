{ inputs, ... }:
let
  mkQuickshell =
    {
      wrapPackage,
      self',
    }:
    {
      binName,
      project,
      extraPkgs ? [ ],
      env ? { },
    }:
    wrapPackage {
      inherit binName extraPkgs env;
      args = [
        "-p"
        "${project}"
      ];
      package = self'.packages.quickshell;
    };
in
{
  tack.inputs = {
    tuishell = {
      url = "git+https://gitea.onelock.org/onelock/tuishell";
      type = "fetch";
      group = "desktop";
    };
    cinamoroll-shell = {
      url = "git+https://gitea.onelock.org/onelock/cinamoroll-shell";
      type = "fetch";
      group = "desktop";
    };
    quickshell = {
      url = "gh:quickshell-mirror/quickshell";
      group = "desktop";
    };
  };
  exo.mods.desktop =
    {
      lib,
      wrapPackage,
      self',
      ...
    }:
    {
      forte.quickshell.enable = true;
      perUser.onelock = {
        forte.hyprland.lua.settings = # lua
          ''
            hl.permission({ binary = "/nix/store/.*/bin/[.]quickshell-wrapped", type = "screencopy", mode = "allow" })
            hl.layer_rule({
              name = "tuishell",
              match = {
                namespace = "^tuishell-.*",
              },
              no_anim = true,
              ignore_alpha = 0.1,
            })
          '';
        forte.hyprland.lua.keybinds =
          {
            "ALT + SHIFT + equal" = "brightness increase";
            "ALT + SHIFT + minus" = "brightness decrease";
            "ALT + SHIFT + W" = "desktop toggleWidgets";
            "SUPER + SPACE" = "dock search";
            "SUPER + ALT + L" = "lock lock";
            "ALT + SHIFT + A " = "booru toggle";
            "Print" = "screenshot toggle";
            "SUPER + V" = "clipboard toggle";
          }
          |> lib.mapAttrsToList (
            key: cmd: # lua
            ''
              hl.bind("${key}", hl.dsp.exec_raw("tuishell ipc call ${cmd}"), { repeating = false })
            ''
          )
          |> lib.join "\n";

        forte.persist.home = {
          files = [ ".netrc" ];
          directories = [ ".cache/tuishell" ];
        };
      };
      perUser.pipi = {
        forte.hyprland.lua.keybinds = # lua
          ''
            hl.bind("Print", hl.dsp.exec_raw("cinamoroll ipc call screenshot toggle"))
          '';
        forte.quickshell.package =
          mkQuickshell
            {
              inherit
                wrapPackage
                self'
                ;
            }
            {
              binName = "cinamoroll";
              project = inputs.cinamoroll-shell;
            };
      };
    };
  exo.skeleton =
    {
      lib,
      wrapPackage,
      self',
      config,
      theme,
      pkgs,
      constants,
      ...
    }:
    let
      cfg = config.forte.quickshell;
    in
    {
      config = lib.mkIf cfg.enable {
        hj = {
          packages = [
            cfg.package
            pkgs.hyprshutdown
            self'.packages.quickshell
          ];
          systemd.services.quickshell = {
            enableDefaultPath = false;
            description = "tuishell";
            after = [ "graphical-session.target" ];
            wantedBy = [ "graphical-session.target" ];
            serviceConfig = {
              Type = "simple";
              ExecStart =
                if constants.username == "onelock" then
                  lib.getExe cfg.package
                else
                  "${lib.getExe self'.packages.vpnrun} ${lib.getExe cfg.package}";
              Restart = "on-failure";
              MemoryHigh = "1024M";
              MemoryMax = "2048M";
            };
          };
        };
      };
      options = {
        forte.quickshell = {
          enable = lib.mkEnableOption "quickshell" // {
            default = true;
          };
          package = lib.mkOption {
            type = lib.types.package;
            default =
              mkQuickshell
                {
                  inherit
                    wrapPackage
                    self'
                    ;
                }
                {
                  binName = "tuishell";
                  project = inputs.tuishell;
                  extraPkgs = [ config.forte.mpv.mpv-wlpaste ];
                  env.TUISHELL_THEME = theme;
                };
          };
        };
      };
    };
  perSystem =
    {
      config,
      lib,
      pkgs,
      packages',
      wrapPackage,
      ...
    }:
    let
      extraPkgs =
        with pkgs.kdePackages;
        [ qtmultimedia ]
        ++ (with pkgs; [
          ddcutil
          imagemagick
          config.remotePackages.cliphist
          cava
          python3
          app2unit
          libnotify
          hyprshutdown
        ]);

      qmlImportPath = lib.makeSearchPath pkgs.kdePackages.qtbase.qtQmlPrefix extraPkgs; # lib/qt-6/qml
      qtPluginPath = lib.makeSearchPath pkgs.kdePackages.qtbase.qtPluginPrefix extraPkgs; # lib/qt-6/plugins
    in
    {
      remotePackages.quickshell = wrapPackage {
        package =
          (packages'.quickshell.override {
            withWayland = true;
            withPipewire = true;
            withQtSvg = true;
            withJemalloc = true;
            withHyprland = true;
            withNetworkManager = true;
            withPolkit = true;
            withPam = true;

            withX11 = false;
            withI3 = false;
          }).overrideAttrs
            { doCheck = false; };
        inherit extraPkgs;
        aliases = [ "qs" ];
        env = {
          QT_QPA_PLATFORMTHEME = "xdgdesktopportal";
          QS_DROP_EXPENSIVE_FONTS = "1";
          QML_IMPORT_PATH = qmlImportPath;
          QML2_IMPORT_PATH = qmlImportPath;
          QT_PLUGIN_PATH = qtPluginPath;
          FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.lucide ]; };
        };
      };
    };
}
