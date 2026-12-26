{
  exo.mods.media =
    {
      pkgs,
      config,
      lib,
      self',
      ...
    }:
    let
      cfg = config.forte.ayugram;
    in
    {
      config = lib.mkIf cfg.enable {
        hj.packages = [ cfg.package ];
        forte.persist.home.directories = [ ".local/share/AyuGramDesktop" ];

        perUser.onelock = {
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                  name           = "Telegram",
                  match          = { class = "com.ayugram.desktop", title = "negative:^Media viewer$" },
                  fullscreen     = false,
                  float          = true,
                  size           = "700 1330",
                  move           = "35 78",
                  workspace      = "special:magic silent",
                  scrolling_width = 0.21,
                  suppress_event = "fullscreen maximize",
              })
              hl.window_rule({
                name             = "Telegram-media",
                match            = { class = "com.ayugram.desktop", title = "^Media viewer$" },
                workspace        = "special:magic silent",
                fullscreen       = false,
                fullscreen_state = "0 1",
                float            = true,
                size             = { 1900, 1100 },
              })
            '';
        };
        perUser.pipi = {
          forte.xdg.desktopEntries = {
            "com.ayugram.desktop" = {
              name = "Telegram";
              genericName = "Internet Messenger";
              exec = "env DESKTOPINTEGRATION=1 ${self'.packages.vpnhost}/bin/vpnhost AyuGram -- %U";
              terminal = false;
              type = "Application";
              icon = "com.ayugram.desktop";
              mimeType = [
                "x-scheme-handler/tg"
                "x-scheme-handler/tonsite"
              ];
              categories = [
                "Chat"
                "Network"
                "InstantMessaging"
                "Qt"
              ];
            };
          };
          forte.hyprland.lua.window-rules = # lua
            ''
              hl.window_rule({
                name            = "Telegram",
                match           = { class = "com.ayugram.desktop", title = "negative:^Media viewer$" },
                fullscreen      = false,
                scrolling_width = 0.5,
                workspace       = "7 silent",
                suppress_event = "fullscreen maximize",
              })
              hl.window_rule({
                name             = "Telegram-media",
                match            = { class = "com.ayugram.desktop", title = "^Media viewer$" },
                workspace        = "7 silent",
                fullscreen       = false,
                fullscreen_state = "0 1",
                float            = true,
                size             = { 1900, 1100 },
              })
            '';
        };
      };
      options.forte.ayugram = {
        enable = lib.mkEnableOption "ayugram" // {
          default = true;
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.ayugram-desktop;
        };
      };
    };
}
