{
  tack.inputs = {
    nixpkgs = {
      url = "gh:nixos/nixpkgs/nixos-unstable";
      group = "core";
    };
    disko = {
      url = "gh:nix-community/disko";
      group = "core";
    };
    systems = {
      url = "gh:nix-systems/default-linux";
      group = "core";
    };
    rom = {
      url = "gh:manic-systems/rom";
      group = "core";
    };
  };

  perSystem = { packages', ... }: { remotePackages = { inherit (packages') rom; }; };

  exo.core =
    {
      pkgs,
      lib,
      constants,
      config,
      self',
      ...
    }:
    {
      system.stateVersion = "25.11";
      nix = {
        channel.enable = false; # required for nix-shell -p to work, set it to true if needed
        optimise.automatic = true;
        package = lib.mkDefault pkgs.nixVersions.latest;
        settings = {
          allow-import-from-derivation = false;
          trusted-users = [ constants.username ];
          # Binary Cache
          substituters = [ "https://onelock.cachix.org" ];
          trusted-public-keys = [ "onelock.cachix.org-1:Wyy9XrWqFKcPxkZXQg5yZXtsbKTbkaga44UWRJfgqEg=" ];
          experimental-features = [
            "nix-command"
            "flakes"
            "pipe-operators"
          ];
          auto-optimise-store = true;
          use-xdg-base-directories = true;
          warn-dirty = false;
          keep-outputs = true;
          keep-derivations = true;
        };
        extraOptions = "!include ${config.sops.secrets.nix_extra_config.path}";
      };
      sops.secrets.nix_extra_config.owner = constants.username;
      programs.nano.enable = lib.mkForce false;
      nixpkgs = {
        config = {
          allowUnfree = false;
          allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) config.forte.allowUnfree;
        };
      };

      environment.systemPackages = [
        self'.packages.rom
        pkgs.dix
      ];
      hj.xdg.config.files = {
        "rom/config.toml".text = # bash
          ''
            format = "tree"
            summary = "full"
            icons = "nerd"
            legend = "table"
          '';
      };

      programs.fish.shellAbbrs = {
        nb = "rom build";
        nd = "rom develop";
        nr = "rom run";
        tr = "rom run .#tack-rebuild";
      };
      programs.fish.shellFunctions.__rom_nix_complete.body = # fish
        ''
          set -l tokens (commandline --current-process --tokenize --cut-at-cursor)
          set -l current (commandline --current-token --cut-at-cursor)
          set -l rest $tokens[2..-1]
          set -l at (contains -i -- '--' $rest)
          if test -n "$at"
            set -e rest[$at]
          end
          set -l nix_args nix $rest
          set -l response (env NIX_GET_COMPLETIONS=(count $nix_args) $nix_args $current)
          string collect -- $response[2..-1]
        '';
      programs.fish.interactiveShellInit =
        # fish
        ''
          complete -c rom -f -a '(__rom_nix_complete)'
        '';
    };

  exo.mods.desktop = {
    forte.xdg.desktopEntries."nixos-manual".noDisplay = true;
  };
  exo.skeleton =
    { lib, ... }:
    {
      options.forte.allowUnfree = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
    };
}
