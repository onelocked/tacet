{ lib, ... }:
let
  wrapperModule =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      config = {
        makeWrapperArgs =
          (
            config.env
            |> lib.mapAttrsToList (
              name: value: [
                "--set"
                name
                (if lib.isPath value then "${value}" else toString value)
              ]
            )
            |> lib.concatLists
          )
          ++ lib.optionals (config.extraPkgs != [ ]) [
            "--prefix"
            "PATH"
            ":"
            (config.extraPkgs |> lib.makeBinPath)
          ]
          ++ (
            config.args
            |> lib.concatMap (value: [
              "--add-flag"
              value
            ])
          )
          ++ (
            config.runShell
            |> lib.concatMap (value: [
              "--run"
              value
            ])
          );
        wrapper =
          let
            inherit (config)
              package
              binName
              files
              makeWrapperArgs
              ;
            paths = lib.unique config.paths;
            aliases = lib.unique (lib.remove binName config.aliases);
            sourceBin = package.meta.mainProgram or (lib.getName package);
            flattenFiles =
              prefix: attrs:
              lib.concatLists (
                lib.mapAttrsToList (
                  name: value:
                  let
                    target = if prefix == "" then name else "${prefix}/${name}";
                  in
                  if lib.isAttrs value && !lib.isDerivation value then
                    flattenFiles target value
                  else
                    [
                      {
                        name = target;
                        inherit value;
                      }
                    ]
                ) attrs
              );
            partitioned = flattenFiles "" files |> builtins.partition (file: lib.isString file.value);
            textFiles = partitioned.right |> lib.imap0 (index: file: file // { key = "f${toString index}"; });
            linkFiles = partitioned.wrong;
          in
          pkgs.runCommandLocal "${if binName == sourceBin then lib.getName package else binName}-wrapped"
            (
              {
                nativeBuildInputs = with pkgs; [
                  makeWrapper
                  lndir
                ];
                meta = removeAttrs (package.meta or { }) [ "outputsToInstall" ] // {
                  mainProgram = binName;
                };
                passAsFile = textFiles |> map (file: file.key);
              }
              // (
                textFiles
                |> map (file: {
                  name = file.key;
                  value = file.value;
                })
                |> lib.listToAttrs
              )
            )
            (
              let
                wrapperArgs = lib.escapeShellArgs makeWrapperArgs;
              in
              #bash
              ''
                mkdir -p $out
                lndir -silent ${package} $out
                ${paths |> lib.concatMapStringsSep "\n" (pkgPath: "lndir -silent ${pkgPath} $out")}

                ${
                  linkFiles
                  |> lib.concatMapStringsSep "\n" (
                    file:
                    if lib.isList file.value then
                      #bash
                      ''
                        mkdir -p "$out/"${lib.escapeShellArg file.name}
                        ${lib.concatMapStringsSep "\n" (v: ''
                          if [ -d ${lib.escapeShellArg v} ]; then
                            lndir -silent ${lib.escapeShellArg v} "$out/"${lib.escapeShellArg file.name}
                          else
                            ln -sf ${lib.escapeShellArg v} "$out/"${lib.escapeShellArg file.name}/
                          fi
                        '') file.value}
                      ''
                    else
                      #bash
                      ''
                        mkdir -p "$out/"${lib.escapeShellArg (dirOf file.name)}
                        rm -rf -- "$out/"${lib.escapeShellArg file.name}
                        ln -s ${lib.escapeShellArg file.value} "$out/"${lib.escapeShellArg file.name}
                      ''
                  )
                }

                ${
                  textFiles
                  |> lib.concatMapStringsSep "\n" (
                    file: # bash
                    ''
                      rm -rf -- "$out/"${lib.escapeShellArg file.name}
                      install -Dm644 "''$${file.key}Path" "$out/"${lib.escapeShellArg file.name}
                    ''
                  )
                }

                if [ ! -e "$out/bin/"${lib.escapeShellArg binName} ]; then
                  makeWrapper ${lib.getExe' package sourceBin} "$out/bin/"${lib.escapeShellArg binName} ${wrapperArgs}
                else
                  wrapProgram "$out/bin/"${lib.escapeShellArg binName} ${wrapperArgs}
                fi
                ${lib.optionalString (binName != sourceBin) ''
                  # Renamed wrapper: drop the original binary, otherwise the
                  # output still provides (unwrapped) $out/bin/${sourceBin}
                  # and collides with any other wrapper of the same package
                  # in a profile. List the old name in `aliases` to keep it
                  # as a wrapped alias. Symlinks to the original binary (e.g.
                  # upstream aliases) would bypass the wrapper, so drop them too.
                  for entry in "$out/bin"/*; do
                    [ -L "$entry" ] || continue
                    target=$(readlink -f -- "$entry" 2>/dev/null || readlink -- "$entry")
                    if [ "''${target##*/}" = ${lib.escapeShellArg sourceBin} ]; then
                      rm -f -- "$entry"
                    fi
                  done
                  rm -f "$out/bin/"${lib.escapeShellArg sourceBin}
                ''}
                ${lib.optionalString (binName != sourceBin && !(lib.elem sourceBin aliases)) ''
                  # Unless the old name is kept as an alias below, its man
                  # page, desktop entry and shell completions would point
                  # at the removed binary, so drop those too.
                  if [ -d "$out/share/man" ]; then
                    find "$out/share/man" -name ${lib.escapeShellArg "${sourceBin}.*"} -delete
                  fi
                  if [ -d "$out/share/applications" ]; then
                    find "$out/share/applications" -maxdepth 1 -name ${lib.escapeShellArg "${sourceBin}.desktop"} -delete
                  fi
                  if [ -d "$out/share/fish/vendor_completions.d" ]; then
                    find "$out/share/fish/vendor_completions.d" -maxdepth 1 -name ${lib.escapeShellArg "${sourceBin}.fish"} -delete
                  fi
                  if [ -d "$out/share/zsh/site-functions" ]; then
                    find "$out/share/zsh/site-functions" -maxdepth 1 -name ${lib.escapeShellArg "_${sourceBin}"} -delete
                  fi
                  if [ -d "$out/share/bash-completion/completions" ]; then
                    find "$out/share/bash-completion/completions" -maxdepth 1 -name ${lib.escapeShellArg sourceBin} -delete
                  fi
                ''}
                ${
                  aliases
                  |> lib.concatMapStringsSep "\n" (
                    alias:
                    "rm -rf -- \"$out/bin/\"${lib.escapeShellArg alias}\nln -sf \"$out/bin/\"${lib.escapeShellArg binName} \"$out/bin/\"${lib.escapeShellArg alias}"
                  )
                }
              ''
            );
      };
      options = {
        package = lib.mkOption {
          type = lib.types.package;
          description = "The main package to wrap.";
          example = lib.literalExpression "pkgs.foot";
        };

        paths = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = ''
            Additional packages to symlink into the output directory.
            Earlier entries win on file collisions; the main package always wins.
          '';
        };

        binName = lib.mkOption {
          type = lib.types.str;
          default = config.package.meta.mainProgram or (lib.getName config.package);
          defaultText = lib.literalExpression "config.package.meta.mainProgram or (lib.getName config.package)";
          apply =
            name:
            assert lib.assertMsg (
              name != "" && name != "." && name != ".." && !lib.hasInfix "/" name
            ) "wrapPackage: binName must be a plain file name, got '${name}'";
            name;
          description = ''
            Name of the wrapped binary at $out/bin/<binName>. When it differs
            from the package's main program, the original binary, its man
            page, desktop entry and shell completions are removed from the
            output; list the old name in `aliases` to keep it as an alias
            for the wrapped binary.
          '';
        };

        args = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Additional command-line arguments. Each element is passed as a
            single argument (makeWrapper's `--add-flag`).
          '';
          example = lib.literalExpression ''[ "--config" "/etc/foo.conf" ]'';
        };

        env = lib.mkOption {
          type =
            with lib.types;
            attrsOf (oneOf [
              str
              path
              int
            ]);
          default = { };
          apply =
            env:
            assert lib.assertMsg
              (builtins.all (name: builtins.match "[A-Za-z_][A-Za-z0-9_]*" name != null) (builtins.attrNames env))
              "wrapPackage: env names must be valid shell identifiers, got ${builtins.toJSON (builtins.attrNames env)}";
            env;
          description = ''
            Environment variables set by the wrapper (via `--set`).
            Path values are copied into the store.
          '';
          example = {
            LC_ALL = "C.UTF-8";
            FOO_CONFIG = "/etc/foo.conf";
          };
        };

        extraPkgs = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Packages prepended to PATH at runtime.";
        };

        files = lib.mkOption {
          type =
            let
              leaf =
                with lib.types;
                either
                  (listOf (oneOf [
                    str
                    path
                    package
                  ]))
                  (oneOf [
                    str
                    path
                    package
                  ]);
              tree = lib.types.either leaf (lib.types.attrsOf tree);
            in
            lib.types.attrsOf tree;
          default = { };
          apply =
            files:
            let
              leafPaths =
                prefix: attrs:
                lib.concatMap (
                  name:
                  let
                    target = if prefix == "" then name else "${prefix}/${name}";
                    value = attrs.${name};
                  in
                  if lib.isAttrs value && !lib.isDerivation value then leafPaths target value else [ target ]
                ) (builtins.attrNames attrs);
              validPath =
                path:
                path != ""
                && builtins.all (segment: segment != "" && segment != "." && segment != "..") (
                  lib.splitString "/" path
                );
            in
            assert lib.assertMsg (builtins.all validPath (leafPaths "" files))
              "wrapPackage: files paths must be relative with no empty, '.' or '..' segments, got ${builtins.toJSON (leafPaths "" files)}";
            files;
          description = ''
            Files to add to the wrapper output. String values are written
            verbatim; use a path, a package, or a single-element list to
            symlink something instead. Lists are treated as link sources and
            merged with `lndir` (directories) or symlinked (files). Attribute
            sets are treated as nested directories.
          '';
          example = lib.literalExpression ''
            {
              "configuration/foo.toml" = "key = 1";
              "share/thing" = pkgs.somePackage;
            }
          '';
        };

        aliases = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          apply =
            aliases:
            assert lib.assertMsg (builtins.all (
              alias: alias != "" && alias != "." && alias != ".." && !lib.hasInfix "/" alias
            ) aliases) "wrapPackage: aliases must be plain file names, got ${builtins.toJSON aliases}";
            aliases;
          description = "Additional names for the wrapped binary in $out/bin.";
        };

        runShell = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Commands to run before executing the main program. They run after `env` and `extraPkgs` have been applied.";
        };

        makeWrapperArgs = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Raw arguments passed to makeWrapper/wrapProgram after the arguments generated from the other options.";
        };

        wrapper = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          description = "The built, wrapped derivation.";
        };
      };
    };

  wrap =
    pkgs: spec:
    let
      evaluated = lib.evalModules {
        modules = [ wrapperModule ] ++ lib.toList spec;
        specialArgs = { inherit pkgs; };
      };
    in
    evaluated.config.wrapper.overrideAttrs (old: {
      passthru = (old.passthru or { }) // {
        inherit (evaluated.config) package;
        override =
          newSpec:
          let
            # Deep-merge specs, but treat derivations as leaves: they are
            # attrsets, and recursing would leak the old package's
            # passthru/meta into its replacement.
            mergeSpecs =
              a: b:
              if lib.isAttrs a && lib.isAttrs b && !lib.isDerivation a && !lib.isDerivation b then
                lib.mapAttrs (
                  name: _value:
                  if builtins.hasAttr name a && builtins.hasAttr name b then
                    mergeSpecs a.${name} b.${name}
                  else if builtins.hasAttr name b then
                    b.${name}
                  else
                    a.${name}
                ) (a // b)
              else
                b;
          in
          wrap pkgs (
            if lib.isAttrs spec && lib.isAttrs newSpec then
              mergeSpecs spec newSpec
            # Module specs append instead: list options concatenate and
            # scalar conflicts need mkForce, unlike the attrset path above
            # where lists are replaced.
            else
              lib.toList spec ++ lib.toList newSpec
          );
      };
    });

  wrapFunctor = pkgs: {
    inherit pkgs;
    __functor = self: spec: wrap pkgs spec;
    # Self-reference placeholder: Nix substitutes this with the out path of
    # whichever derivation embeds it, so it is only valid inside a wrapPackage
    # spec (env, args, files) -- not in plain strings elsewhere.
    out = placeholder "out";
    toml = (pkgs.formats.toml { }).generate "config.toml";
    json = (pkgs.formats.json { }).generate "config.json";
    yaml = (pkgs.formats.yaml { }).generate "config.yaml";
    ini = (pkgs.formats.ini { }).generate "config.ini";
  };
in
{
  exo.core =
    { pkgs, ... }:
    {
      _module.args.wrapPackage = wrapFunctor pkgs;
    };
  perSystem =
    { pkgs, ... }:
    let
      dummy = pkgs.runCommandLocal "dummy" { passthru.onlyDummy = "old"; } ''
        mkdir -p $out/bin/d $out/share/things $out/share/textdir $out/share/applications $out/share/man/man1 $out/share/fish/vendor_completions.d $out/share/zsh/site-functions $out/share/bash-completion/completions
        printf '#!${pkgs.bash}/bin/bash\necho "args=$* var=$TEST_VAR conf=$(cat "$CONF_FILE")"\n' > $out/bin/dummy
        chmod +x $out/bin/dummy
        ln -s dummy $out/bin/dummy-alias
        touch $out/bin/d/placeholder
        printf 'inner\n' > $out/share/things/inner
        printf 'textinner\n' > $out/share/textdir/inner
        printf '[Desktop Entry]\nExec=dummy\n' > $out/share/applications/dummy.desktop
        printf 'man\n' > $out/share/man/man1/dummy.1
        printf 'fish\n' > $out/share/fish/vendor_completions.d/dummy.fish
        printf 'zsh\n' > $out/share/zsh/site-functions/_dummy
        printf 'bash\n' > $out/share/bash-completion/completions/dummy
      '';
      dummy2 = pkgs.runCommandLocal "dummy2" { passthru.onlyDummy2 = "new"; } ''
        mkdir -p $out/bin
        printf '#!${pkgs.bash}/bin/bash\necho dummy2-ran\n' > $out/bin/dummy2
        chmod +x $out/bin/dummy2
      '';
      other = pkgs.runCommandLocal "other" { } ''
        mkdir -p $out
        printf 'linked\n' > $out/marker
      '';
      wrapped = wrapFunctor pkgs {
        package = dummy;
        env = {
          TEST_VAR = "ok";
          CONF_FILE = "${pkgs.lib.placeholder "out"}/conf.txt";
          SELF_PATH = ./wrapPackage.nix;
        };
        args = [ "hello" ];
        aliases = [ "d" ];
        files = {
          "conf.txt" = "filecontent";
          "share/things" = other;
          "share/textdir" = "textcontent";
          "with space.txt" = "spacecontent";
        };
      };
      overridden = wrapped.passthru.override {
        env.TEST_VAR = "changed";
      };
      overriddenPackage = wrapped.passthru.override {
        package = dummy2;
      };
      packageLeak =
        if builtins.hasAttr "onlyDummy" overriddenPackage.passthru.package.passthru then
          "leaked"
        else
          "clean";
      renamed = wrapFunctor pkgs {
        package = dummy;
        binName = "renamed";
        env = {
          TEST_VAR = "renamed-var";
          CONF_FILE = "${pkgs.lib.placeholder "out"}/share/things/inner";
        };
      };
      renamedAlias = wrapFunctor pkgs {
        package = dummy;
        binName = "renamed";
        aliases = [ "dummy" ];
        env = {
          TEST_VAR = "alias-var";
          CONF_FILE = "${pkgs.lib.placeholder "out"}/share/things/inner";
        };
      };
    in
    {
      _module.args.wrapPackage = wrapFunctor pkgs;
      checks.wrapPackage = pkgs.runCommandLocal "wrapPackage-check" { } ''
        set -e
        test "$(${wrapped}/bin/dummy world)" = "args=hello world var=ok conf=filecontent"
        test "$(${wrapped}/bin/d)" = "args=hello var=ok conf=filecontent"
        test -L ${wrapped}/share/things
        test "$(cat ${wrapped}/conf.txt)" = filecontent
        test "$(cat ${wrapped}/share/textdir)" = textcontent
        test "$(cat "${wrapped}/with space.txt")" = spacecontent
        test -e ${wrapped}/share/man/man1/dummy.1
        case "$(cat ${wrapped}/bin/dummy)" in *"SELF_PATH='/nix/store/"*) ;; *) echo path-env-not-store-copied; exit 1;; esac
        test "$(${overridden}/bin/dummy)" = "args=hello var=changed conf=filecontent"
        test "$(${overriddenPackage}/bin/dummy2)" = dummy2-ran
        test "${packageLeak}" = clean
        test -L ${wrapped}/bin/dummy-alias
        test "$(${renamed}/bin/renamed)" = "args= var=renamed-var conf=inner"
        test ! -e ${renamed}/bin/dummy
        test ! -e ${renamed}/bin/dummy-alias
        test ! -e ${renamed}/share/man/man1/dummy.1
        test ! -e ${renamed}/share/applications/dummy.desktop
        test ! -e ${renamed}/share/fish/vendor_completions.d/dummy.fish
        test ! -e ${renamed}/share/zsh/site-functions/_dummy
        test ! -e ${renamed}/share/bash-completion/completions/dummy
        test "$(${renamedAlias}/bin/dummy)" = "args= var=alias-var conf=inner"
        test -e ${renamedAlias}/share/applications/dummy.desktop
        test -e ${renamedAlias}/share/man/man1/dummy.1
        mkdir -p $out
      '';
    };
}
