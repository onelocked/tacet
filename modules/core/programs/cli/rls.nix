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
        ls = "${self'.packages.rls}/bin/rls --git --show-links";
        la = "${self'.packages.rls}/bin/rls --show-hidden --show-links --git";
      };
    };
}
