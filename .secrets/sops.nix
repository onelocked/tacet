{ inputs, ... }:
{
  tack.inputs.sops-nix = {
    url = "gh:Mic92/sops-nix";
    group = "core";
  };
  exo.core =
    {
      pkgs,
      config,
      constants,
      ...
    }:
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];
      nixpkgs.overlays = [ inputs.sops-nix.overlays.default ];
      environment.systemPackages = with pkgs; [ sops ];
      sops = {
        useSystemdActivation = true;
        age = {
          # Persisted hosts read the key from the persist store (it must exist
          # before impermanence links it); hosts without persistence keep it
          # in their real home.
          keyFile =
            if config.forte.persist.enable then
              "/persist${config.hj.directory}/.config/sops/age/keys.txt"
            else
              "${config.hj.directory}/.config/sops/age/keys.txt";
          # This will generate a new key if the key specified above does not exist
          generateKey = false;
        };
      };
      users.users.${constants.username}.extraGroups = [ config.users.groups.keys.name ];
      forte.persist.home.directories = [ ".config/sops" ];
    };
}
