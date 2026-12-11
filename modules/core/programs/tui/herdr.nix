{
  tack.inputs.herdr = {
    url = "gh:herdrdev/herdr";
    patches = [ "patches/herdr/equalize-panes.patch" ];
  };
  exo.mods.dev = {
    forte.herdr = {
      enable = true;
      settings = {
        onboarding = false;
        theme.name = "terminal";
        ui.pane_equalize_on_split = true;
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
          split_vertical = "prefix+v";
          detach = "prefix+d";
          close_pane = "prefix+q";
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
        package = lib.mkOption {
          type = lib.types.package;
          default = wrapPackage {
            package = packages'.herdr;
            extraPkgs = [ pkgs.libnotify ];
            files.configuration."config.toml" = wrapPackage.toml cfg.settings;
            env.HERDR_CONFIG_PATH = "${wrapPackage.out}/configuration/config.toml";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];
        forte.persist.home.directories = [ ".config/herdr" ];
      };
    };
  perSystem = { packages', ... }: {
    remotePackages.herdr = packages'.herdr.overrideAttrs { doCheck = false; };
  };

}
