{
  exo.core =
    { constants, ... }:
    {
      programs.nh = {
        enable = true;
        flake = constants.homedir + "/NixOS";
        clean.enable = false;
        clean.extraArgs = "--keep-since 4d --keep 3";
      };
      hj.environment.sessionVariables = {
        NH_ROM_LOG = "/tmp/galaxy.log";
      };
    };
}
