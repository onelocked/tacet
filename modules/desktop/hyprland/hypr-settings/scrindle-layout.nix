{
  exo.mods.desktop = {
    perUser.onelock = {
      forte.hyprland.lua.settings = # lua
        ''
          local function rebuild_state(ws)
              if not ws or ws.tiled_layout ~= "scrolling" or (ws.name ~= "3" and ws.name ~= "4") then
                  return
              end
              if hl.get_active_special_workspace() then
                  return
              end

              local count = #hl.get_windows({ workspace = ws, floating = false })
              if count == 1 then
                  hl.dispatch(hl.dsp.layout("colresize " .. column_widths.w169))
              elseif count > 1 and count <= 3 then
                  hl.dispatch(hl.dsp.layout("fit all"))
              end
          end

          hl.on("window.open",    function() rebuild_state(hl.get_active_workspace()) end)
          hl.on("window.destroy", function() rebuild_state(hl.get_active_workspace()) end)
          hl.on("config.reloaded", function() rebuild_state(hl.get_active_workspace()) end)

          hl.on("window.move_to_workspace", function(_win, ws)
              rebuild_state(ws)
              rebuild_state(hl.get_active_workspace())
          end)
        '';
    };
  };
}
