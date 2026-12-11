{
  exo.mods.desktop =
    { config, lib, ... }:
    {
      perUser.onelock = {
        forte.hyprland.lua.keybinds =
          # lua
          ''
            ${lib.optionalString (!config.forte.herdr.enable) # lua
              ''
                hl.bind("SUPER + Q", hl.dsp.window.close())
                hl.bind("SUPER + h", hl.dsp.layout("focus l"))
                hl.bind("SUPER + l", hl.dsp.layout("focus r"))
                hl.bind("SUPER + k", hl.dsp.focus({ direction = "up" }))
                hl.bind("SUPER + j", hl.dsp.focus({ direction = "down" }))
                hl.bind("SUPER + SHIFT + h", hl.dsp.layout("swapcol l"))
                hl.bind("SUPER + SHIFT + l", hl.dsp.layout("swapcol r"))
              ''
            }
            -- cycle keyboard lang layout
            hl.bind("CTRL + Space", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"))

            -- fullscreen keybind
            hl.bind("SUPER + M", function()
                local win = hl.get_active_window()
                if not win then return end

                if win.fullscreen ~= 0 then
                    hl.dispatch(hl.dsp.window.fullscreen({ action = "unset" }))
                    hl.dispatch(hl.dsp.window.float({ action = "off" }))
                else
                    hl.dispatch(hl.dsp.window.fullscreen({ action = "set" }))
                end
            end)

            -- cycle between floating and tiled focus
            hl.bind("ALT + TAB", function()
                local window = hl.get_active_window()
                if not window then return end

                if window.floating then
                    hl.dispatch(hl.dsp.window.cycle_next({ next = true, tiled = true, floating = false }))
                else
                    hl.dispatch(hl.dsp.window.cycle_next({ next = true, tiled = false, floating = true }))
                end
            end)

            -- toggle floating
            hl.bind("SUPER + SHIFT + W", function()
              local win = hl.get_active_window()
              if not win then return end

              if win.floating then
                hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
              else
                hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
                hl.dispatch(hl.dsp.window.resize({ x = 2100, y = 1200, relative = false }))
                hl.dispatch(hl.dsp.window.center())
              end
            end)

            hl.bind("SUPER + D", hl.dsp.focus({ workspace = "e+1" }))
            hl.bind("SUPER + U", hl.dsp.focus({ workspace = "e-1" }))

            hl.bind("SUPER + SHIFT + k", hl.dsp.window.move({ workspace = "e-1" }))
            hl.bind("SUPER + SHIFT + j", hl.dsp.window.move({ workspace = "e+1" }))

            -- focus through existing windows with SUPER + scroll
            hl.bind("SUPER + mouse_down", hl.dsp.focus({ direction = "right" }))
            hl.bind("SUPER + mouse_up", hl.dsp.focus({ direction = "left" }))

            -- Move/resize windows with SUPER + LMB/RMB and dragging
            hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
            hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

            -- zoom
            local function toggle_zoom()
              local current = hl.get_config("cursor.zoom_factor")
              local new_zoom = (current == 1) and 3.5 or 1
              hl.config({ cursor = { zoom_factor = new_zoom } })
            end
            hl.bind("SUPER + Z", toggle_zoom)


            hl.bind("SUPER + CTRL + L", function()
                hl.dispatch(hl.dsp.layout("consume_or_expel next"))
                hl.dispatch(hl.dsp.layout("colresize 0.333"))
            end)

            hl.bind("SUPER + CTRL + H", function()
                hl.dispatch(hl.dsp.layout("consume_or_expel prev"))
                hl.dispatch(hl.dsp.layout("colresize 0.333"))
            end)

            hl.bind("SUPER + F", function()
                local ws = hl.get_active_workspace()

                if ws and (ws.name == "2" or ws.name == "3") and ws.windows < 4 then
                    hl.dispatch(hl.dsp.layout("fit all"))
                else
                    hl.dispatch(hl.dsp.layout("fit active"))
                end
            end)

            hl.bind("SUPER + R", function()
              hl.dispatch(hl.dsp.layout("colresize +conf"))
            end)
            hl.bind("SUPER + E", function()
              hl.dispatch(hl.dsp.layout("colresize -conf"))
            end)

            hl.bind("SUPER + C", function()
              local prev = hl.get_config("scrolling.focus_fit_method")

              hl.config({ scrolling = { focus_fit_method = 0 } })
              hl.dispatch(hl.dsp.layout("center"))
              hl.config({ scrolling = { focus_fit_method = prev } })
            end)
          '';
      };
      perUser.pipi = {
        forte.hyprland.lua.keybinds = # lua
          ''
            hl.bind("SUPER + Q", hl.dsp.window.close())
            -- switch keyboard layout
            hl.bind("CTRL + Space", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"))

            -- drag and resize windows
            hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
            hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

            -- set fullscreen
            hl.bind("SUPER + M", function()
              local win = hl.get_active_window()
              if not win then return end

              if win.fullscreen ~= 0 then
                hl.dispatch(hl.dsp.window.fullscreen({ action = "unset" }))
                hl.dispatch(hl.dsp.window.float({ action = "off" }))
              else
                hl.dispatch(hl.dsp.window.fullscreen({ action = "set" }))
              end
            end)

            -- Workspace switching
            hl.bind("SUPER + up", hl.dsp.focus({ workspace = "e-1" }))
            hl.bind("SUPER + down", hl.dsp.focus({ workspace = "e+1" }))
            hl.bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "e+1" }))
            hl.bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "e-1" }))

            -- focus columns
            hl.bind("SUPER + left", hl.dsp.layout("focus l"))
            hl.bind("SUPER + right", hl.dsp.layout("focus r"))

            -- Open new tab in the Browser
            hl.bind("mouse:276", hl.dsp.send_shortcut({ mods = "CTRL", key = "T", window = "class:helium" }))

            -- swap col binds
            hl.bind("SUPER + CTRL + left", hl.dsp.layout("swapcol l"))
            hl.bind("SUPER + CTRL + right", hl.dsp.layout("swapcol r"))


            -- resize column with knob
            hl.bind("code:122", hl.dsp.layout("colresize -0.05"), { repeating = true })
            hl.bind("code:123", hl.dsp.layout("colresize +0.05"), { repeating = true })

            -- noctalia
            hl.bind("ALT + Tab", hl.dsp.exec_cmd("noctalia msg window-switcher hold"))
            hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd("noctalia msg screenshot-region"))

            -- hide windows on steam
            hl.bind("SUPER + H", hl.dsp.window.tag({ tag = "hidden" }))
            hl.window_rule({
              name            = "hidden-tag-rule",
              match           = { tag = "hidden" },

              no_screen_share = true,
              border_color    = "#ff0d2d #ff0d2d",
            })

            -- fit active toggle
            local fitted = false
            hl.bind("SUPER + code:49", function()
              if fitted then
                hl.dispatch(hl.dsp.layout("colresize 0.5"))
              else
                hl.dispatch(hl.dsp.layout("fit active"))
              end
              fitted = not fitted
            end)

            -- center windows
            hl.bind("SUPER + Z", function()
              local win = hl.get_active_window and hl.get_active_window() or nil

              if win and win.floating then
                hl.dispatch(hl.dsp.window.center())
                return
              end

              local prev = hl.get_config("scrolling.focus_fit_method")

              hl.config({ scrolling = { focus_fit_method = 0 } })
              hl.dispatch(hl.dsp.layout("center"))
              hl.config({ scrolling = { focus_fit_method = prev } })
            end)

            -- toggle floating
            hl.bind("SUPER + F", function()
              local win = hl.get_active_window()
              if not win then return end

              if win.floating then
                hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
              else
                hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
                hl.dispatch(hl.dsp.window.resize({ x = 2100, y = 1200, relative = false }))
                hl.dispatch(hl.dsp.window.center())
              end
            end)
          '';
      };
    };
}
