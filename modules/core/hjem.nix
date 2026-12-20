{ inputs, ... }:
{
  tack.inputs.hjem = {
    url = "gh:feel-co/hjem";
    group = "core";
  };
  exo.core =
    {
      lib,
      constants,
      pkgs,
      config,
      ...
    }:
    {
      imports = [
        inputs.hjem.nixosModules.default
        (lib.mkAliasOptionModule [ "hj" ] [ "hjem" "users" constants.username ])
      ];
      hjem.linker = pkgs.smfh;
      programs.bash.loginShellInit = "source ${
        config.hjem.users.${constants.username}.environment.loadEnv
      }";

      hj = {
        enable = true;
        user = constants.username;
        directory = constants.homedir;
        clobberFiles = true;
      };
    };
  perSystem =
    { inputs', ... }:
    {
      remotePackages.hjem-cli = inputs'.hjem.packages.hjem;
    };
}
