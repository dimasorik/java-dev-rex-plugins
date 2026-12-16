local H = require("helper")
local T = {}

-- One session with three tabs: renamed, named "Window <id>" by Rex, and without a terminal title.
local function api()
  local titles = { b1 = "nvim README.md", b2 = "zsh" }
  return {
    call = function(method)
      if method == "session.list" then
        return { sessions = { { session_id = "s1", label = "demo" } } }
      end
      return { windows = {
        { window_id = "w1", label = "homerew", focused_block_id = "b1" },
        { window_id = "w2", label = "Window 0b640170", focused_block_id = "b2" },
        { window_id = "w3", label = "", focused_block_id = "b3" },
      } }
    end,
    block = { call = function(_, what, args)
      if what == "title" then return { title = titles[args.block_id] or "" } end
      return { pwd = "file://host" .. (os.getenv("HOME") or "") .. "/my%20docs" }
    end },
  }
end

T["tabs.collect titles renamed tabs by name, others by terminal title"] = function()
  H.fake_rex(); H.fresh("tabs")
  local tabs = require("tabs")
  local items = {}
  tabs.collect(api(), nil, items, "w2")
  H.eq(#items, 3, "tabs")
  H.eq(items[1].title, "homerew", "renamed tab")
  H.has(items[1].subtitle, "nvim README.md", "terminal title in the subtitle")
  H.has(items[1].subtitle, "~/my docs", "short, decoded path")
  H.eq(items[2].title, "zsh", "Rex's own label is ignored")
  H.eq(items[2].detail, "current", "current tab")
  H.eq(items[3].title, "Tab 3", "no title at all")
  H.eq(items[1].id, "s1|w1", "id")
end

T["tabs action selects the first tab whose title matches"] = function()
  local r = H.fake_rex(); H.fresh("tabs")
  local a = api()
  r.call, r.block = a.call, a.block
  r.session.view = function() return { active_window_id = "w1" } end
  require("tabs").setup{ key = "cmd+shift+t", servers = false }
  H.eq(r.binds["cmd+shift+t"], "goto_tab", "key")
  local res = r.actions.goto_tab.run({ session_id = "s1" }, { tab = "ZSH" })
  H.eq(res.window_id, "w2", "matched window")
  H.eq(r.queued[1].method, "session.select", "selects the tab")
  local ok, err = pcall(r.actions.goto_tab.run, {}, { tab = "nothing" })
  H.eq(ok, false, "no match fails")
  H.has(err, "no tab matching nothing")
end

return T
