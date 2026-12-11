{
  exo.mods.dev =
    { pkgs, wrapPackage, ... }:
    {
      forte.persist.home.directories = [ ".config/herdr" ];
      hj.packages = [
        (wrapPackage {
          package = pkgs.herdr;
          files.configuration."config.toml" = wrapPackage.toml {
            onboarding = false;
            theme.name = "terminal";
            keys = {
              prefix = "ctrl+p";
              split_vertical = "prefix+v";
              detach = "prefix+d";
              close_pane = "prefix+q";
            };
          };
          env.HERDR_CONFIG_PATH = "${wrapPackage.out}/configuration/config.toml";
        })
      ];
    };
}
