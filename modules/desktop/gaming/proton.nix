{
  tack.inputs =
    {
      proton-ge = {
        url = "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/{tag}/{tag}-x86_64.tar.gz";
        tag = "GE-Proton{version}";
      };
      proton-cachyos = {
        url = "https://github.com/CachyOS/proton-cachyos/releases/download/{tag}/proton-cachyos-{version}-slr-x86_64_v3.tar.xz";
        tag = "cachyos-{version}-slr";
      };
      proton-dw = {
        url = "https://dawn.wine/dawn-winery/dwproton/releases/download/{tag}/{tag}-x86_64.tar.xz";
        tag = "dwproton-{version}";
      };
    }
    |> builtins.mapAttrs (
      _: input:
      input
      // {
        type = "fixed";
        unpack = "tarball";
        group = "gaming";
      }
    );
  perSystem =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    {
      packages =
        let
          mkProton =
            name:
            { pname, tool }:
            pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
              inherit pname;
              inherit (inputs._meta.${name}) version;

              src = inputs.${name};

              dontUnpack = true;
              dontConfigure = true;
              dontBuild = true;

              outputs = [
                "out"
                "steamcompattool"
              ];

              installPhase = ''
                # Make it impossible to add to an environment. You should use the appropriate NixOS option.
                # Also leave some breadcrumbs in the file.
                echo "${finalAttrs.pname} should not be installed into environments. Please use programs.steam.extraCompatPackages instead." > $out

                mkdir $steamcompattool
                ln -s $src/* $steamcompattool
                rm $steamcompattool/compatibilitytool.vdf
                cp $src/compatibilitytool.vdf $steamcompattool
              '';

              preFixup = ''
                substituteInPlace "$steamcompattool/compatibilitytool.vdf" \
                  --replace-fail "${tool}" "${finalAttrs.pname}-NIX"
              '';
            });
        in
        {
          proton-ge = {
            pname = "Proton-GE";
            tool = "${inputs._meta.proton-ge.tag}-x86_64";
          };
          proton-cachyos = {
            pname = "Proton-CachyOS";
            tool = "proton-${inputs._meta.proton-cachyos.tag}-x86_64_v3";
          };
          proton-dw = {
            pname = "Proton-DW";
            tool = "${inputs._meta.proton-dw.tag}-x86_64";
          };
        }
        |> lib.mapAttrs mkProton;
    };
  exo.mods.gaming = { self', ... }: {
    programs.steam = {
      extraCompatPackages = with self'.packages; [
        proton-ge
        proton-cachyos
        proton-dw
      ];
    };
  };
}
