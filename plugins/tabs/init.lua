-- Tabs plugin for Rex: "Go to Tab…", a command palette picker of every tab in every session.
--
--   require("tabs").setup()                       -- command palette only
--   require("tabs").setup{ key = "cmd+shift+t" }  -- also bind a key
--
-- See README.md for every option.
local M = {}

M.defaults = {
  action   = "goto_tab",
  title    = "Go to Tab…",
  category = "Tabs",
  key      = false,          -- no shortcut by default
  servers  = true,           -- also list tabs from other Rex servers (rex.servers())
}

local TERM = "com.superlogical.terminal"
local HOME = os.getenv("HOME") or ""

local function short_path(pwd)
  if not pwd then return nil end
  local p = pwd:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  if HOME ~= "" and p:sub(1, #HOME) == HOME then p = "~" .. p:sub(#HOME + 1) end
  return p
end

-- Tabs of every session on one server. `api` is `rex` or `rex.server(label)`.
function M.collect(api, server, items, current)
  local list = api.call("session.list")
  if not list or not list.sessions then return end
  for _, s in ipairs(list.sessions) do
    local view = api.call("session.view", { session_id = s.session_id })
    for i, w in ipairs(view and view.windows or {}) do
      local args = { session_id = s.session_id, block_id = w.focused_block_id }
      local t = w.focused_block_id and api.block.call(TERM, "title", args)
      local p = w.focused_block_id and api.block.call(TERM, "pwd", args)
      local term = t and t.title ~= "" and t.title or nil
      -- A tab the user renamed is found by that name; Rex labels the others "Window <id>".
      local label = w.label and w.label ~= "" and not w.label:match("^Window %x+$") and w.label or nil
      local title = label or term or ("Tab " .. i)
      local sub = (server and (server .. " · ") or "") .. (s.label or "session")
      local path = short_path(p and p.pwd)
      if path then sub = sub .. "  ·  " .. path end
      if label and term then sub = sub .. "  ·  " .. term end
      items[#items + 1] = {
        id = s.session_id .. "|" .. w.window_id, title = title, subtitle = sub, icon = "terminal",
        detail = w.window_id == current and "current" or tostring(i),
      }
    end
  end
end

function M.run(o, ctx, args)
  local current
  if ctx.session_id then
    local v = rex.session.view{ session_id = ctx.session_id }
    current = v and v.active_window_id
  end
  local items = {}
  M.collect(rex, nil, items, current)
  if o.servers and rex.servers then
    for _, label in ipairs(rex.servers()) do pcall(M.collect, rex.server(label), label, items, current) end
  end
  if #items == 0 then error("no tabs found", 0) end

  local id = args.tab
  if id and not id:find("|") then            -- non-interactive: first title containing the text
    local want = id:lower()
    id = nil
    for _, it in ipairs(items) do
      if it.title:lower():find(want, 1, true) then id = it.id; break end
    end
    if not id then error("no tab matching " .. args.tab, 0) end
  end
  id = id or rex.ui.pick{ title = "Go to Tab", placeholder = "Filter tabs by title, session or folder",
                          items = items }
  if not id or not id:find("|") then return end
  local session_id, window_id = id:match("^(.-)|(.*)$")
  rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
  return { session_id = session_id, window_id = window_id }
end

function M.setup(opts)
  local o = {}
  for k, v in pairs(M.defaults) do o[k] = v end
  for k, v in pairs(opts or {}) do o[k] = v end

  rex.action{
    name = o.action, title = o.title, category = o.category,
    description = "Pick any tab in any session by its title, session or folder, and show it.",
    keywords = "tab window switch jump go session list find",
    args = { tab = "string?" },
    run = function(ctx, args) return M.run(o, ctx, args or {}) end,
  }
  if o.key then rex.bind(o.key, o.action) end
  return M
end

return M
