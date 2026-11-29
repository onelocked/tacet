{
  tack.inputs = {
    scroll-overview = {
      url = "gh:onelocked/hyprland-scroll-overview/master";
      type = "fetch";
      group = "hypr";
    };
  };

  exo.mods.desktop =
    { self', constants, ... }:
    {
      forte.hyprland.plugins = [ self'.legacyPackages.scrolloverview ];
      forte.hyprland.lua.scroll-overview = # lua
        ''
          hl.permission("${self'.legacyPackages.scrolloverview}/lib/libscrolloverview.so", "plugin", "allow")
          local function isPluginLoaded(name)
            for _, p in ipairs(hl.get_loaded_plugins()) do
              if p.name == name then
                return true
              end
            end
            return false
          end

          hl.on("config.reloaded", function()
            if isPluginLoaded("scrolloverview") then
              hl.config({
                plugin = {
                  scrolloverview = {
                    gesture_distance = 300,
                    scale = 0.40,
                    workspace_gap = 15,
                    layout = "vertical",
                    wallpaper = 0,
                    blur = false,
                    shadow = {
                      enabled = false,
                    },
                  },
                },
              })

              hl.bind("${if constants.username == "onelock" then "SUPER + G" else "SUPER + Tab"}", function()
                  hl.plugin.scrolloverview.overview("toggle all")
              end)

              -- blur follows the overview state
              hl.on("scrolloverview.opened", function(monitor)
                  hl.config({
                      decoration = {
                          blur = { enabled = false },
                      },
                  })
              end)

              hl.on("scrolloverview.closed", function(monitor)
                  hl.config({
                      decoration = {
                          blur = { enabled = true },
                      },
                  })
              end)
            end
          end)
        '';
    };

  perSystem =
    {
      self',
      inputs,
      pkgs,
      ...
    }:
    {
      legacyPackages = {
        scrolloverview = self'.packages.hyprland.stdenv.mkDerivation (finalAttrs: {
          pname = "scrolloverview";
          version = inputs._meta.scroll-overview.rev;
          src = inputs.scroll-overview;

          nativeBuildInputs = [ pkgs.pkg-config ];
          buildInputs = [
            pkgs.lua5_4
            self'.packages.hyprland
          ]
          ++ self'.packages.hyprland.buildInputs;

          enableParallelBuilding = true;
          dontUseCmakeConfigure = true;

          buildPhase = ''
            runHook preBuild
            export SCROLLOVERVIEW_BUILD_VERSION="${finalAttrs.version}"
            make all
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            mkdir -p "$out/lib"
            mv scrolloverview.so "$out/lib/libscrolloverview.so"
            runHook postInstall
          '';

          meta = {
            homepage = "https://github.com/yayuuu/hyprland-scroll-overview";
            description = "scroll overview";
            platforms = self'.packages.hyprland.meta.platforms or [ ];
          };
        });
      };
    };
}
