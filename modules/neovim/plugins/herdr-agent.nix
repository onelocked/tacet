{
  neovim.mods =
    { mkRaw, ... }:
    {
      extraConfigLua = # lua
        ''
          -- <leader>aa: insert @file[/:lines] into the workspace agent's input box, then focus it.

          local function list_agents()
            local herdr = vim.fn.exepath("herdr")
            if herdr == "" then
              return nil
            end
            local res = vim.system({ herdr, "agent", "list" }, { text = true }):wait()
            if res.code ~= 0 or not res.stdout then
              return nil
            end
            local ok, decoded = pcall(vim.json.decode, res.stdout)
            local agents = ok and decoded.result and decoded.result.agents
            if type(agents) ~= "table" then
              return nil
            end
            return vim.tbl_filter(function(a)
              return a.pane_id ~= nil
            end, agents)
          end

          local function agents_for_here(agents)
            local ws = vim.env.HERDR_WORKSPACE_ID
            if ws and ws ~= "" then
              return vim.tbl_filter(function(a)
                return a.workspace_id == ws
              end, agents)
            end
            local cwd = vim.fn.getcwd()
            local best_len, best = -1, {}
            for _, a in ipairs(agents) do
              local dir = a.cwd
              if dir and dir ~= "" and (cwd == dir or vim.startswith(cwd, dir .. "/")) then
                if #dir > best_len then
                  best_len = #dir
                  best = { a }
                elseif #dir == best_len then
                  table.insert(best, a)
                end
              end
            end
            return best
          end

          local function capture()
            local raw = vim.api.nvim_buf_get_name(0)
            if raw == "" then
              return nil
            end
            local path = vim.fn.fnamemodify(raw, ":.")
            local mode = vim.api.nvim_get_mode().mode
            if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
              return { path = path }
            end
            -- '<,'> lag in visual mode; use live ends.
            local sp, ep = vim.fn.getpos("v"), vim.fn.getpos(".")
            if ep[2] < sp[2] then
              sp, ep = ep, sp
            end
            return { path = path, srow = sp[2], erow = ep[2] }
          end

          _G.herdr_ask = function()
            local herdr = vim.fn.exepath("herdr")
            if herdr == "" then
              return vim.notify("herdr not found in PATH", vim.log.levels.WARN)
            end
            local agents = list_agents()
            if not agents then
              return vim.notify("Could not list herdr agents", vim.log.levels.WARN)
            end
            local candidates = agents_for_here(agents)
            if #candidates == 0 then
              return vim.notify("No herdr agent in this workspace", vim.log.levels.WARN)
            end
            local agent = candidates[1]
            for _, a in ipairs(candidates) do
              if a.focused then
                agent = a
                break
              end
            end

            local snap = capture()
            if not snap then
              return vim.notify("No file to pass", vim.log.levels.WARN)
            end
            local text
            if snap.srow then
              text = snap.srow == snap.erow and string.format("@%s:%d ", snap.path, snap.srow)
                or string.format("@%s:%d-%d ", snap.path, snap.srow, snap.erow)
            else
              text = "@" .. snap.path .. " "
            end

            local res = vim.system({ herdr, "pane", "send-text", agent.pane_id, text }, { text = true }):wait()
            if res.code ~= 0 then
              return vim.notify("Could not send to agent pane " .. agent.pane_id, vim.log.levels.WARN)
            end

            if _G.focus_herdr_pane and _G.focus_herdr_kitty_window then
              local ws = _G.focus_herdr_pane(agent.pane_id)
              _G.focus_herdr_kitty_window(ws)
            else
              vim.system({ herdr, "agent", "focus", agent.pane_id }, { text = true }):wait()
            end
          end
        '';

      keymaps = [
        {
          mode = [
            "n"
            "x"
          ];
          key = "<leader>aa";
          action = mkRaw "function() _G.herdr_ask() end";
          options = {
            desc = "Pass file/selection to workspace agent";
            silent = true;
            noremap = true;
          };
        }
      ];
    };
}
