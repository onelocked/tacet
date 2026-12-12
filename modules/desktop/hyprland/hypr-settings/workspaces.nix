{
  exo.mods.desktop = {
    perUser.onelock = {
      forte.hyprland.lua = {
        workspaces =
          # lua
          ''
            -- persist workspaces 1 to 5
            for i = 1, 6 do
              hl.workspace_rule({ workspace = tostring(i), persistent = true })
            end

            -- Switch workspaces with SUPER + [0-9]
            -- Move active window to a workspace with SUPER + SHIFT + [0-9]
            for i = 1, 10 do
              local key = i % 10 -- 10 maps to key 0
              hl.bind("SUPER + " .. key, hl.dsp.focus({ workspace = i }))
              hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
            end

            -- special workspace (scratchpad)
            hl.bind("SUPER + S", hl.dsp.workspace.toggle_special("magic"))
            hl.bind("SUPER + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

            -- dynamically calculate the scrolling_width for aspect ratios of 16:9 and 21:9
            local gaps_out = 8
            local gaps_in = 4
            local border_size = 3

            hl.config({ general = { gaps_out = gaps_out, gaps_in = gaps_in, border_size = border_size } })

            column_widths = {}

            local function apply_widths()
              local monitor = hl.get_active_monitor()
              if not monitor then
                return
              end

              local W, H = monitor.width, monitor.height
              local res = monitor.reserved or { top = 0, bottom = 0, left = 0, right = 0 }

              local usable_w = W - res.left - res.right - 2 * gaps_out
              local usable_h = H - res.top - res.bottom - 2 * gaps_out

              local inner_h = usable_h - 2 * border_size

              local function width_for(ratio, gaps_in_sides)
                local content_w = math.floor(ratio * inner_h + 0.5)
                local col_px = content_w + 2 * border_size + gaps_in_sides * gaps_in
                return col_px / usable_w
              end

              column_widths.w169 = width_for(16 / 9, 2)
              column_widths.w219 = width_for(21 / 9, 2)

              hl.config({ scrolling = { column_width = column_widths.w169 } })

              local prefixes = {
                ["1"] = "0.333,0.5,0.667",
                ["2"] = "0.333,0.5,0.667",
                ["3"] = "0.333,0.5",
                ["4"] = "0.333,0.5",
                ["6"] = "0.5",
                ["special:magic"] = "0.5",
              }
              local single_column = { ["3"] = true, ["4"] = true }
              for ws, prefix in pairs(prefixes) do
                local w = prefix .. "," .. column_widths.w169
                if not single_column[ws] then
                  w = w .. "," .. column_widths.w219
                end
                hl.workspace_rule({ workspace = ws, layout_opts = { explicit_column_widths = w } })
              end
            end

            local function refresh()
              hl.timer(apply_widths, { timeout = 200, type = "oneshot" })
            end

            apply_widths()

            hl.on("layer.opened", refresh)
            hl.on("layer.closed", refresh)
            hl.on("config.reloaded", refresh)

            hl.workspace_rule {
              workspace = "5",
              layout_opts = {
                explicit_column_widths = "0.333,0.5"
              }
            }
          '';
      };
    };
    perUser.pipi = {
      forte.hyprland.lua.workspaces = # lua
        ''
          -- persist workspaces  1- 7
          for i = 1, 7 do
            hl.workspace_rule({ workspace = tostring(i), persistent = true })
          end

          for i = 1, 10 do
            local key = i % 10
            hl.bind("SUPER + " .. key, hl.dsp.focus({ workspace = i }))
            hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
          end

          hl.workspace_rule({ workspace = "1", monitor = "DP-1" })
          hl.workspace_rule({ workspace = "2", monitor = "DP-1" })
          hl.workspace_rule({ workspace = "3", monitor = "DP-1" })
          hl.workspace_rule({ workspace = "4", monitor = "DP-1" })
          hl.workspace_rule({ workspace = "5", monitor = "DP-1" })

          hl.workspace_rule({ workspace = "6", monitor = "HDMI-A-1" })
          hl.workspace_rule({ workspace = "7", monitor = "HDMI-A-1" })

          hl.workspace_rule({ workspace = "6", layout_opts = { direction = "down" } })
          hl.workspace_rule({ workspace = "7", layout_opts = { direction = "down" } })

          -- special workspace (scratchpad)
          hl.bind("SUPER + Z", hl.dsp.workspace.toggle_special("magic"))
          hl.bind("SUPER + X", hl.dsp.window.move({ workspace = "special:magic" }))
        '';
    };
  };
}
