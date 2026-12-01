{
  tack.inputs = {
    manix = {
      url = "gh:manic-systems/manix";
      group = "nix";
    };
  };
  perSystem = { packages', ... }: {
    remotePackages.manix = packages'.manix.overrideAttrs {
      doCheck = false;
    };
  };
  exo.core = { self', ... }: {
    nix.package = self'.packages.manix;
    nix.settings.reject-flake-config = true;
  };
}
