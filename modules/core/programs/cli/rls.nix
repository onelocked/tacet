{
  tack.inputs.rls.url = "gh:onelocked/rls";

  perSystem = { packages', ... }: {
    remotePackages.rls = packages'.rls;
  };

  exo.core =
    { self', ... }:
    {
      hj.packages = [ self'.packages.rls ];
      environment.shellAliases = {
        ls = "${self'.packages.rls}/bin/rls";
        la = "${self'.packages.rls}/bin/rls --show-hidden";
      };
    };
}
