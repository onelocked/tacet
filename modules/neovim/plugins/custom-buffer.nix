{
  neovim.mods = { mkRaw, lib, ... }: {
    extraConfigLua = # lua
      ''
        local function realpath(path)
          return vim.uv.fs_realpath(path) or vim.fn.fnamemodify(path, ":p")
        end
        _G.realpath = realpath

        local function jump(pos)
          pcall(vim.api.nvim_win_set_cursor, 0, pos)
          vim.cmd("normal! zz")
        end

        local focus_kitty_window
        local focus_herdr_pane
        local focus_herdr_kitty_window

        -- $HERDR_PANE_ID goes stale after a pane move; --current resolves live.
        local function current_herdr_pane_id()
          if vim.env.HERDR_ENV ~= "1" or not vim.env.HERDR_PANE_ID then
            return nil
          end
          local herdr = vim.fn.exepath("herdr")
          if herdr ~= "" then
            local res = vim.system({ herdr, "pane", "current", "--current" }, { text = true }):wait()
            if res.code == 0 and res.stdout then
              local ok, decoded = pcall(vim.json.decode, res.stdout)
              local id = ok and decoded.result and decoded.result.pane and decoded.result.pane.pane_id
              if id then
                return id
              end
            end
          end
          return vim.env.HERDR_PANE_ID
        end

        -- focus_window=true: self-focus (external RPC callers).
        _G.nvim_focus_file = function(target, pos, focus_window)
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            local name = vim.api.nvim_buf_get_name(buf)
            if name ~= "" and vim.bo[buf].buflisted and realpath(name) == target then
              local wins = vim.fn.win_findbuf(buf)
              if #wins > 0 then
                vim.api.nvim_set_current_win(wins[1])
              else
                vim.api.nvim_set_current_buf(buf)
              end
              if pos then
                jump(pos)
              end
              local kitty_id = vim.env.KITTY_WINDOW_ID
              local herdr_pane_id = current_herdr_pane_id()
              if focus_window then
                if herdr_pane_id then
                  local workspace_id = focus_herdr_pane(herdr_pane_id)
                  focus_herdr_kitty_window(workspace_id)
                elseif kitty_id then
                  focus_kitty_window(kitty_id)
                end
              end
              return {
                found = true,
                kitty_id = kitty_id,
                herdr_pane_id = herdr_pane_id,
              }
            end
          end
          return nil
        end

        focus_kitty_window = function(id)
          if id and id ~= "" then
            pcall(vim.fn.jobstart, { "kitty", "@", "focus-window", "-m", "id:" .. id }, { detach = true })
          end
        end

        -- No absolute pane focus; workspace+tab focus, then BFS neighbor hops.
        focus_herdr_pane = function(pane_id)
          local herdr = vim.fn.exepath("herdr")
          if herdr == "" or not pane_id or pane_id == "" then
            return
          end

          local function run(args)
            local res = vim.system(args, { text = true }):wait()
            if res.code ~= 0 then
              return nil
            end
            return res.stdout
          end
          local function fetch(args)
            local out = run(args)
            if not out then
              return nil
            end
            local ok, decoded = pcall(vim.json.decode, out)
            return ok and decoded or nil
          end

          local info = fetch({ herdr, "pane", "get", pane_id })
          local pane_info = info and info.result and info.result.pane
          if not pane_info then
            return
          end
          local workspace_id = pane_info.workspace_id
          if workspace_id then
            run({ herdr, "workspace", "focus", workspace_id })
          end
          if pane_info.tab_id then
            run({ herdr, "tab", "focus", pane_info.tab_id })
          end

          local layout_data = fetch({ herdr, "pane", "layout", "--pane", pane_id })
          local layout = layout_data and layout_data.result and layout_data.result.layout
          if not layout or not layout.panes then
            return workspace_id
          end
          local start = layout.focused_pane_id
          if not start or start == pane_id then
            return workspace_id
          end

          local rects = {}
          for _, p in ipairs(layout.panes) do
            rects[p.pane_id] = p.rect
          end
          if not rects[start] or not rects[pane_id] then
            return workspace_id
          end

          local function neighbor(from, dir)
            local a = rects[from]
            local best, best_overlap = nil, 0
            for id, r in pairs(rects) do
              if id ~= from then
                local adjacent, overlap = false, 0
                if dir == "right" then
                  adjacent = r.x == a.x + a.width
                  overlap = math.min(a.y + a.height, r.y + r.height) - math.max(a.y, r.y)
                elseif dir == "left" then
                  adjacent = r.x + r.width == a.x
                  overlap = math.min(a.y + a.height, r.y + r.height) - math.max(a.y, r.y)
                elseif dir == "down" then
                  adjacent = r.y == a.y + a.height
                  overlap = math.min(a.x + a.width, r.x + r.width) - math.max(a.x, r.x)
                elseif dir == "up" then
                  adjacent = r.y + r.height == a.y
                  overlap = math.min(a.x + a.width, r.x + r.width) - math.max(a.x, r.x)
                end
                if adjacent and overlap > best_overlap then
                  best_overlap = overlap
                  best = id
                end
              end
            end
            return best
          end

          local visited = { [start] = true }
          local parent = {}
          local queue = { start }
          while #queue > 0 do
            local cur = table.remove(queue, 1)
            if cur == pane_id then
              break
            end
            for _, dir in ipairs({ "left", "right", "up", "down" }) do
              local nb = neighbor(cur, dir)
              if nb and not visited[nb] then
                visited[nb] = true
                parent[nb] = { from = cur, dir = dir }
                table.insert(queue, nb)
              end
            end
          end
          if not visited[pane_id] then
            return workspace_id
          end

          local hops = {}
          local cur = pane_id
          while parent[cur] do
            table.insert(hops, 1, { from = parent[cur].from, dir = parent[cur].dir })
            cur = parent[cur].from
          end
          for _, hop in ipairs(hops) do
            run({ herdr, "pane", "focus", "--direction", hop.dir, "--pane", hop.from })
          end
          return workspace_id
        end

        -- Also raise the kitty window hosting herdr (fg process = herdr).
        focus_herdr_kitty_window = function(workspace_id)
          local kitty = vim.fn.exepath("kitty")
          if kitty == "" or not vim.env.KITTY_LISTEN_ON then
            return
          end

          local res = vim.system({ kitty, "@", "ls" }, { text = true }):wait()
          if res.code ~= 0 or not res.stdout then
            return
          end
          local ok, decoded = pcall(vim.json.decode, res.stdout)
          if not ok or type(decoded) ~= "table" then
            return
          end

          local matches = {}
          for _, oswin in ipairs(decoded) do
            for _, tab in ipairs(oswin.tabs or {}) do
              for _, win in ipairs(tab.windows or {}) do
                for _, proc in ipairs(win.foreground_processes or {}) do
                  local cmd = proc.cmdline and proc.cmdline[1] or ""
                  if vim.fs.basename(cmd) == "herdr" then
                    table.insert(matches, { id = win.id, title = win.title })
                    break
                  end
                end
              end
            end
          end
          if #matches == 0 then
            return
          end

          local chosen = matches[1]
          if #matches > 1 and workspace_id then
            local herdr = vim.fn.exepath("herdr")
            if herdr ~= "" then
              local wres = vim.system({ herdr, "workspace", "get", workspace_id }, { text = true }):wait()
              if wres.code == 0 and wres.stdout then
                local wok, wdecoded = pcall(vim.json.decode, wres.stdout)
                local label = wok and wdecoded.result and wdecoded.result.workspace and wdecoded.result.workspace.label
                if label then
                  for _, m in ipairs(matches) do
                    if m.title and m.title:match(": (.+)$") == label then
                      chosen = m
                      break
                    end
                  end
                end
              end
            end
          end

          focus_kitty_window(tostring(chosen.id))
        end

        _G.focus_herdr_pane = focus_herdr_pane
        _G.focus_herdr_kitty_window = focus_herdr_kitty_window

        local function focus_hit(hit)
          if hit.herdr_pane_id and hit.herdr_pane_id ~= "" then
            if hit.herdr_pane_id ~= vim.env.HERDR_PANE_ID then
              local workspace_id = focus_herdr_pane(hit.herdr_pane_id)
              focus_herdr_kitty_window(workspace_id)
            end
          elseif hit.kitty_id and hit.kitty_id ~= "" then
            focus_kitty_window(hit.kitty_id)
          end
        end

        _G.focus_if_open_elsewhere = function(path, pos)
          local target = realpath(path)
          local hit = _G.nvim_focus_file(target, pos)
          if hit then
            focus_hit(hit)
            return true
          end

          for _, socket in ipairs(vim.fn.serverlist({ peer = true })) do
            if socket ~= vim.v.servername then
              local ok, chan = pcall(vim.fn.sockconnect, "pipe", socket, { rpc = true })
              if ok and chan > 0 then
                local req_ok, result = pcall(
                  vim.rpcrequest, chan, "nvim_exec_lua",
                  "return _G.nvim_focus_file(...)",
                  { target, pos }
                )
                pcall(vim.fn.chanclose, chan)
                if req_ok and type(result) == "table" then
                  focus_hit(result)
                  return true
                end
              end
            end
          end
          return false
        end

        _G.edit_or_focus = function(path, pos)
          if _G.focus_if_open_elsewhere(path, pos) then
            return true
          end
          vim.cmd("edit " .. vim.fn.fnameescape(path))
          if pos then
            jump(pos)
          end
          return false
        end

        _G.open_in_kitty = function(file, line, col)
          local nvim = vim.fn.exepath("nvim")
          local cmd = { "kitty", "-1", nvim ~= "" and nvim or "nvim" }
          if line and col then
            table.insert(cmd, string.format("+call cursor(%d, %d)", line, col))
          elseif line then
            table.insert(cmd, "+" .. line)
          end
          table.insert(cmd, vim.fn.fnamemodify(file, ":p"))
          local ok, job = pcall(vim.fn.jobstart, cmd, { detach = true })
          return ok and type(job) == "number" and job > 0
        end

        _G.open_in_herdr = function(file, line, col)
          local herdr = vim.fn.exepath("herdr")
          if herdr == "" then
            return false
          end

          local direction = "right"
          local layout = vim.system({ herdr, "pane", "layout", "--current" }, { text = true }):wait()
          if layout.code == 0 and layout.stdout then
            local ok, decoded = pcall(vim.json.decode, layout.stdout)
            local panes = ok and decoded.result and decoded.result.layout and decoded.result.layout.panes
            for _, pane in ipairs(panes or {}) do
              if pane.pane_id == vim.env.HERDR_PANE_ID and pane.rect then
                if pane.rect.width < pane.rect.height then
                  direction = "down"
                end
                break
              end
            end
          end

          local split = vim
            .system({
              herdr,
              "pane",
              "split",
              "--current",
              "--direction",
              direction,
              "--cwd",
              vim.fn.fnamemodify(file, ":p:h"),
              "--focus",
            }, { text = true })
            :wait()
          if split.code ~= 0 or not split.stdout then
            return false
          end

          local ok, decoded = pcall(vim.json.decode, split.stdout)
          local pane_id = ok and decoded.result and decoded.result.pane and decoded.result.pane.pane_id
          if not pane_id then
            return false
          end

          local nvim = vim.fn.exepath("nvim")
          local parts = { vim.fn.shellescape(nvim ~= "" and nvim or "nvim") }
          if line and col then
            table.insert(parts, vim.fn.shellescape(string.format("+call cursor(%d, %d)", line, col)))
          elseif line then
            table.insert(parts, vim.fn.shellescape("+" .. line))
          end
          table.insert(parts, vim.fn.shellescape(vim.fn.fnamemodify(file, ":p")))

          local run = vim.system({ herdr, "pane", "run", pane_id, table.concat(parts, " ") }):wait()
          return run.code == 0
        end

        _G.move_buf_to_kitty = function()
          local buf = vim.api.nvim_get_current_buf()
          local name = vim.api.nvim_buf_get_name(buf)
          if name == "" or vim.bo[buf].buftype ~= "" then
            vim.notify("Nothing to move: not a file buffer", vim.log.levels.WARN)
            return
          end
          if #vim.fn.getbufinfo({ buflisted = 1 }) <= 1 then
            return
          end

          vim.cmd("silent update")
          local pos = vim.api.nvim_win_get_cursor(0)
          local opened = false
          if vim.env.HERDR_ENV == "1" and vim.env.HERDR_PANE_ID then
            opened = _G.open_in_herdr(name, pos[1], pos[2] + 1)
          end
          if not opened then
            opened = _G.open_in_kitty(name, pos[1], pos[2] + 1)
          end
          if not opened then
            vim.notify("Failed to open a new window", vim.log.levels.WARN)
            return
          end

          if _G.Snacks and Snacks.bufdelete then
            Snacks.bufdelete(buf)
          else
            vim.cmd("bnext | bdelete " .. buf)
          end
        end

        vim.api.nvim_create_user_command("Kedit", function(opts)
          _G.open_in_kitty(opts.args)
        end, { nargs = 1, complete = "file" })

        vim.api.nvim_create_user_command("Kmove", _G.move_buf_to_kitty, {})

        _G.LazygitEdit = function(path, line)
          vim.defer_fn(function()
            _G.edit_or_focus(path, line > 0 and { line, 0 } or nil)
          end, 100)
          return 0
        end
      '';

    keymaps = [
      {
        mode = "n";
        key = "W";
        action = "<cmd>lua _G.move_buf_to_kitty()<cr>";
        options = {
          desc = "Move buffer to new window (herdr split or kitty)";
          silent = true;
        };
      }
    ];

    nito.yazi.settings = {
      open_file_function = mkRaw ''
        function(chosen_file)
          _G.edit_or_focus(chosen_file)
        end
      '';
    };

    plugins.snacks.settings.picker =
      let
        confirmKey = (lib.nixvim.listToUnkeyedAttrs [ "focus_or_edit" ]) // {
          mode = [
            "n"
            "i"
          ];
        };
      in
      {
        win = {
          input.keys."<CR>" = confirmKey;
          list.keys."<CR>" = confirmKey;
        };
        actions = {
          focus_or_edit = mkRaw ''
            function(picker, item, action)
              if not item or not (item.file or item._path) then
                return picker:action("confirm")
              end

              local raw = item._path or item.file
              local target
              if raw:sub(1, 1) == "/" or raw:sub(1, 1) == "~" then
                target = _G.realpath(vim.fn.fnamemodify(raw, ":p"))
              else
                local base = item.cwd or picker.cwd or vim.fn.getcwd()
                target = _G.realpath(vim.fn.fnamemodify(base .. "/" .. raw, ":p"))
              end

              local main_win = picker.main
              if main_win and vim.api.nvim_win_is_valid(main_win) then
                local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(main_win))
                if name ~= "" and _G.realpath(name) == target then
                  picker:close()
                  if item.pos then
                    pcall(vim.api.nvim_win_set_cursor, main_win, { item.pos[1], item.pos[2] })
                    vim.api.nvim_win_call(main_win, function() vim.cmd("normal! zz") end)
                  end
                  return
                end
              end

              if _G.focus_if_open_elsewhere(target, item.pos) then
                picker:close()
                return
              end

              return picker:action("confirm")
            end
          '';
        };
      };
  };
}
