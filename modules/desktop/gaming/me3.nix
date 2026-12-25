{
  exo.mods.gaming =
    {
      config,
      self',
      constants,
      ...
    }:
    {
      hj.packages = [ self'.packages.me3 ];

      forte.xdg.desktopEntries."nightreign-modded" = {
        name = "ELDEN RING NIGHTREIGN";
        genericName = "Action RPG";
        comment = "Launch ELDEN RING NIGHTREIGN with mods";
        exec = "${config.forte.gaming.mangohud.package}/bin/mangohud ${self'.packages.me3}/bin/me3 --steam-dir ${constants.homedir}/.local/share/Steam launch -p ${constants.homedir}/Documents/nightreign-mods/nightreign.me3";
        icon = "steam_icon_2622380";
        categories = [ "Game" ];
        terminal = false;
        type = "Application";
      };
    };
  tack.inputs.me3 = {
    url = "gh:garyttierney/me3";
    type = "fetch";
    group = "gaming";
  };
  perSystem =
    {
      lib,
      pkgs,
      inputs,
      self',
      ...
    }:
    {
      remotePackages.me3 =
        let
          version = inputs._meta.me3.rev;
          src = inputs.me3;

          compatToolPaths = lib.concatStringsSep ":" [
            self'.packages.proton-ge.steamcompattool
            self'.packages.proton-cachyos.steamcompattool
            self'.packages.proton-dw.steamcompattool
          ];

          # me3 creates a pipe under /tmp needed by the compat tool subprocess
          steam-run =
            (pkgs.steam.override {
              privateTmp = false;
            }).run-free;

          toolchain = (inputs.rust-overlay.lib.mkRustBin { } pkgs).stable.latest.default;

          rustPlatform = pkgs.makeRustPlatform {
            cargo = toolchain;
            rustc = toolchain;
          };

          windowsToolchain = toolchain.override {
            targets = [ "x86_64-pc-windows-gnu" ];
          };

          windowsRustPlatform = pkgs.pkgsCross.mingw-msvcrt-x86_64.makeRustPlatform {
            cargo = windowsToolchain;
            rustc = windowsToolchain;
          };

          me3-cli = rustPlatform.buildRustPackage (final: {
            pname = "me3-cli";
            inherit version src;
            cargoLock = {
              lockFile = src + "/Cargo.lock";
              allowBuiltinFetchGit = true;
            };

            # Wrap the compat tool subprocess to support proton's pressure vessel
            patches = [
              (pkgs.replaceVars
                (pkgs.writeText "steam-run.patch" # rust
                  ''
                    diff --git a/crates/cli/src/commands/launch/strategy/compat_tool.rs b/crates/cli/src/commands/launch/strategy/compat_tool.rs
                    index 5e361ba..51f7098 100644
                    --- a/crates/cli/src/commands/launch/strategy/compat_tool.rs
                    +++ b/crates/cli/src/commands/launch/strategy/compat_tool.rs
                    @@ -260,7 +260,7 @@ impl CompatToolLaunchStrategy {
                             tool_paths: Vec<String>,
                             app_id: u32,
                             base_dirs: Vec<PathBuf>,
                    -    ) -> color_eyre::Result<()> {
                    +    ) -> color_eyre::Result<OsString> {
                             // <https://gitlab.steamos.cloud/steamrt/steam-runtime-tools/-/blob/main/docs/steam-compat-tool-interface.md>
                             command.env("STEAM_COMPAT_CLIENT_INSTALL_PATH", steam.path());
                             command.env("STEAM_COMPAT_INSTALL_PATH", install_dir);
                    @@ -330,9 +330,7 @@ impl CompatToolLaunchStrategy {

                             debug!(?ld_preload, "setting new LD_PRELOAD");

                    -        command.env("LD_PRELOAD", ld_preload);
                    -
                    -        Ok(())
                    +        Ok(ld_preload)
                         }
                     }

                    @@ -394,18 +392,15 @@ impl LaunchStrategy for CompatToolLaunchStrategy {
                                 tool = parent_tool;
                             }

                    -        let mut command = Command::new(
                    -            args.pop_front()
                    -                .ok_or_eyre("Compat Tool produced invalid command")?,
                    -        );
                    -        command.args(args);
                    -        command.arg(exe);
                    -        command.arg("--");
                    -        command.args(exe_args);
                    +        let program = args
                    +            .pop_front()
                    +            .ok_or_eyre("Compat Tool produced invalid command")?;

                             base_dirs.push(exe.parent().unwrap().to_path_buf());

                    -        Self::setup_steam_linux_runtime_env(
                    +        let mut command = Command::new("@steamRun@");
                    +
                    +        let ld_preload = Self::setup_steam_linux_runtime_env(
                                 &mut command,
                                 steam,
                                 install_dir,
                    @@ -414,6 +409,18 @@ impl LaunchStrategy for CompatToolLaunchStrategy {
                                 app_id,
                                 base_dirs,
                             )?;
                    +
                    +        let mut ld_preload_arg = OsString::from("LD_PRELOAD=");
                    +        ld_preload_arg.push(ld_preload);
                    +
                    +        command.env_remove("LD_PRELOAD");
                    +        command.arg("env");
                    +        command.arg(ld_preload_arg);
                    +        command.arg(program);
                    +        command.args(args);
                    +        command.arg(exe);
                    +        command.arg("--");
                    +        command.args(exe_args);
                             Ok(command)
                         }
                     }
                  ''
                )
                {
                  steamRun = lib.getExe steam-run;
                }
              )
            ];

            cargoBuildFlags = [
              "--package"
              "me3-cli"
            ];

            cargoTestFlags = final.cargoBuildFlags;

            postInstall = ''
              install -Dm444 distribution/linux/me3-launch.desktop \
                $out/share/applications/me3-launch.desktop
              install -Dm444 distribution/linux/me3.xml \
                $out/share/mime/packages/me3.xml
              install -Dm444 distribution/assets/me3.png \
                $out/share/icons/hicolor/128x128/apps/me3.png
            '';
          });

          me3-windows = windowsRustPlatform.buildRustPackage (final: {
            pname = "me3-windows";
            inherit version src;
            cargoLock = {
              lockFile = src + "/Cargo.lock";
              allowBuiltinFetchGit = true;
            };

            # The vendored mimalloc-sys git crate lacks the C sources from its repo; keep rev in sync with Cargo.lock
            MIMALLOC_SRC_DIR = pkgs.fetchFromGitHub {
              owner = "microsoft";
              repo = "mimalloc";
              rev = "d152301e379fd5040408a9a1f60b4b0db9811ab4";
              hash = "sha256-/R9tNeeCFZPK5MXVKDrimT9wNNa92vUHQM67EHBbOAE=";
            };

            CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS = "-Clink-arg=-lmcfgthread";
            RUSTC_BOOTSTRAP = 1;

            cargoBuildFlags = [
              "--package"
              "me3-launcher"
              "--package"
              "me3-mod-host"
            ];

            cargoTestFlags = final.cargoBuildFlags;

            # Remove useless libme3_mod_host.dll.a
            postInstall = ''
              rm -r $out/lib
            '';
          });
        in
        pkgs.symlinkJoin {
          inherit version;
          pname = "me3";

          paths = [
            me3-cli
            me3-windows
          ];

          nativeBuildInputs = [ pkgs.makeWrapper ];

          postBuild = ''
            wrapProgram $out/bin/me3 \
              --set WINEPATH $out/bin \
              --add-flags "--windows-binaries-dir $out/bin" \
              --prefix STEAM_EXTRA_COMPAT_TOOLS_PATHS : "${compatToolPaths}"
          '';
        };
    };
}
