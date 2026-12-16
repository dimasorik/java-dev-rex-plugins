-- Test helpers: a fake `rex` global that records what a plugin registers, and small asserts.
-- Run every test with `lua test/run.lua` from the repository root.
package.path = "plugins/?.lua;plugins/?/init.lua;" .. package.path

local H = {}

local function q(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
H.q = q

-- A fresh fake `rex`. rex.exec really runs the command, so find/docker discovery works on temp dirs.
function H.fake_rex()
  local r = { actions = {}, binds = {}, splits = {}, labels = {}, queued = {}, picks = {} }
  r.action = function(a) r.actions[a.name] = a end
  r.bind = function(key, action) r.binds[key] = action end
  r.exec = function(argv)
    local parts = {}
    for i, a in ipairs(argv) do parts[i] = q(a) end
    local p = io.popen(table.concat(parts, " ") .. " 2>/dev/null")
    local out = p:read("*a")
    local ok = p:close()
    return { ok = ok == true, stdout = out, stderr = "" }
  end
  r.layout = { block = function(spec) return spec end }
  r.session = {
    new_split = function(spec)
      r.splits[#r.splits + 1] = spec
      return { block_ids = { "block-" .. #r.splits } }
    end,
    set_block_label = function(a) r.labels[a.block_id] = a.label end,
  }
  r.block = { call = function() return nil end }
  r.client = { queue = function(method, args) r.queued[#r.queued + 1] = { method = method, args = args } end }
  r.ui = { pick = function(spec) r.picks[#r.picks + 1] = spec; return nil end }
  _G.rex = r
  return r
end

-- A fresh temp directory, removed by H.cleanup().
local temps = {}
function H.tempdir()
  local p = io.popen("mktemp -d"); local d = p:read("*l"); p:close()
  temps[#temps + 1] = d
  return d
end
function H.cleanup()
  for _, d in ipairs(temps) do os.execute("rm -rf " .. q(d)) end
  temps = {}
end

function H.write(path, text)
  os.execute("mkdir -p " .. q(path:match("^(.*)/[^/]+$")))
  local f = assert(io.open(path, "w")); f:write(text); f:close()
end

-- `sh -n` parses the script without running it: generated shell must at least be valid.
function H.valid_sh(script)
  local f = os.tmpname()
  local h = assert(io.open(f, "w")); h:write(script); h:close()
  local ok = os.execute("sh -n " .. q(f) .. " 2>/dev/null")
  os.remove(f)
  return ok == true
end

function H.eq(got, want, what)
  if got ~= want then
    error(("%s: expected %s, got %s"):format(what or "value", tostring(want), tostring(got)), 2)
  end
end

function H.has(text, part, what)
  if not tostring(text):find(part, 1, true) then
    error(("%s: %q not found in %q"):format(what or "text", part, tostring(text)), 2)
  end
end

-- Fresh copies of the plugin modules, so each test starts from a clean setup.
function H.fresh(...)
  for _, name in ipairs{ ... } do package.loaded[name] = nil end
end

return H
