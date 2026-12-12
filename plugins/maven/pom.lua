-- Maven project discovery: finds pom.xml files near a directory and reads their coordinates.
local M = {}

local function read(path)
  local f = io.open(path, "r"); if not f then return nil end
  local s = f:read("*a"); f:close(); return s
end

function M.exists(path)
  local f = io.open(path, "r"); if f then f:close(); return true end
  return false
end

-- Nearest of dir and its ancestors that contains name. Stops at the git repository
-- root (a .git directory or submodule .git file), so a stray ~/mvnw is never used.
function M.find_up(dir, name)
  local d = dir:gsub("/+$", "")
  while d and d ~= "" do
    if M.exists(d .. "/" .. name) then return d .. "/" .. name end
    if M.exists(d .. "/.git") then return nil end
    d = d:match("^(.*)/[^/]+$")
  end
  return nil
end

-- Keep only top-level coordinates: drop blocks whose <artifactId>/<name> would mislead.
local IGNORED = { "parent", "dependencies", "dependencyManagement", "build", "profiles",
                  "reporting", "pluginRepositories", "repositories",
                  "distributionManagement", "developers", "scm", "properties" }
local function strip(xml, t) return (xml:gsub("<" .. t .. "[%s>].-</" .. t .. ">", "")) end
local function tag(xml, t) return (xml:match("<" .. t .. ">%s*(.-)%s*</" .. t .. ">")) end

function M.parse(path)
  local xml = read(path); if not xml then return nil end
  xml = xml:gsub("<!%-%-.-%-%->", "")
  local parent = xml:match("<parent>(.-)</parent>") or ""
  for _, t in ipairs(IGNORED) do xml = strip(xml, t) end
  local modules = {}
  for m in (xml:match("<modules>(.-)</modules>") or ""):gmatch("<module>%s*(.-)%s*</module>") do
    modules[#modules + 1] = m
  end
  return {
    artifactId = tag(xml, "artifactId"),
    groupId    = tag(xml, "groupId") or tag(parent, "groupId"),
    name       = tag(xml, "name"),
    packaging  = tag(xml, "packaging") or "jar",
    modules    = modules,
  }
end

-- Projects whose pom.xml is at most `depth` levels below dir (1 = dir itself).
function M.discover(dir, depth)
  local r = rex.exec({ "find", dir, "-mindepth", "1", "-maxdepth", tostring(depth),
                       "-name", "pom.xml", "-not", "-path", "*/target/*",
                       "-not", "-path", "*/node_modules/*" })
  if not r or not r.ok then return {} end
  local found = {}
  for path in r.stdout:gmatch("[^\n]+") do
    local p = M.parse(path)
    if p and p.artifactId then
      p.dir = path:gsub("/pom%.xml$", "")
      found[#found + 1] = p
    end
  end
  table.sort(found, function(a, b) return a.dir < b.dir end)
  return found
end

-- Nearest ancestor of dir (excluding dir) with a pom.xml, e.g. when the pane is in src/.
function M.enclosing(dir)
  local d = dir:gsub("/+$", "")
  while true do
    d = d:match("^(.*)/[^/]+$")
    if not d or d == "" then return nil end
    if M.exists(d .. "/pom.xml") then
      local p = M.parse(d .. "/pom.xml")
      if p and p.artifactId then p.dir = d; return p end
    end
  end
end

-- Projects in dir and one level down; if none, one level deeper; if still none,
-- the project that dir sits inside.
function M.find_projects(dir)
  local found = M.discover(dir, 2)
  if #found == 0 then found = M.discover(dir, 3) end
  if #found == 0 then
    local up = M.enclosing(dir)
    if up then found = { up } end
  end
  return found
end

-- Working directory of a terminal block: file://host/path -> /path
function M.block_dir(block_id)
  if not block_id then return nil end
  local p = rex.block.call("com.superlogical.terminal", "pwd", { block_id = block_id })
  if type(p) ~= "table" or not p.pwd then return nil end
  return (p.pwd:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16)) end))
end

return M
