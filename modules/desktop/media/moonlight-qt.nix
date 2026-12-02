{
  exo.mods.media = {
    programs.moonlight-qt = {
      enable = true;
      capSysNice = true;
    };
    perUser.onelock = {
      forte.hyprland.lua.window-rules = # lua
        ''
          hl.window_rule({
            name            = "Moonlight",
            match           = { class = "com.moonlight_stream.Moonlight", title = "onelock - Moonlight" },
            fullscreen      = false,
            scrolling_width = 0.95,
            content         = "game",
            workspace       = "5 silent",
            immediate       = true,
            no_shadow       = false,
            opacity         = "1 override",
            no_auto_hdr     = true,
          })
          hl.window_rule({
            name             = "Moonlight-window",
            match            = { class = "com.moonlight_stream.Moonlight", title = "negative:onelock - Moonlight" },
            fullscreen       = false,
            no_initial_focus = true,
            suppress_event   = "fullscreen maximize activate activatefocus",
            workspace       = "5 silent",
            decorate         = false,
            opacity          = "1 override",
          })
        '';
    };
    perUser.pipi = {
      forte.hyprland.lua.window-rules = # lua
        ''
          hl.window_rule({
            name            = "Moonlight-no-activate",
            match           = { class = "com.moonlight_stream.Moonlight", title = "Moonlight"},
            fullscreen      = false,
            suppress_event   = "fullscreen maximize activate activatefocus",
            workspace       = "4 silent",
            no_auto_hdr     = true,
          })
          hl.window_rule({
            name             = "Moonlight",
            match            = { class = "com.moonlight_stream.Moonlight", title = "firekeeper - Moonlight" },
            fullscreen       = false,
            scrolling_width  = 0.95,
            no_initial_focus = true,
            content          = "game",
            opacity          = "1 override",
            no_auto_hdr      = true,
          })

          hl.window_rule({
            name             = "Moonlight-lucatiel",
            match            = { class = "com.moonlight_stream.Moonlight", title = "lucatiel - Moonlight" },
            fullscreen       = false,
            scrolling_width  = 0.95,
            no_initial_focus = true,
            content          = "game",
            opacity          = "1 override",
            no_auto_hdr      = true,
          })
        '';
    };
  };
}
