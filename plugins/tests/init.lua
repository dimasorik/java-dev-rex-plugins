-- Tests plugin for Rex: pick a failed test from the Maven or Gradle test reports and open its
-- file at the failing line, in your editor in a split.
--
--   require("tests").setup()                                      -- Alt+Cmd+F, $EDITOR in a split
--   require("tests").setup{ editor = { "subl", "{file}:{line}" }, editor_pane = false }
--
-- Reads the JUnit XML reports (Surefire, Failsafe, Gradle), so it works for Java and Kotlin alike.
-- See README.md for every option.
local pom = require("maven.pom")

local M = {}

M.defaults = {
  action      = "test_failures",
  title       = "Tests: Go to Failed Test…",
  category    = "Tests",
  key         = "alt+cmd+f",        -- false: don't bind a key
  editor      = nil,                -- argv with {file} and {line}; nil: $VISUAL or $EDITOR (else nano) +line file
  editor_pane = true,               -- false: start the editor in the background (GUI editors: subl, idea, code)
  shell       = nil,                -- default $SHELL, else /bin/sh
  shell_args  = { "-lic" },         -- login + interactive, so your rc file sets $EDITOR and PATH
  label_suffix = "-edit",
}

local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local ENT = { lt = "<", gt = ">", quot = '"', apos = "'", amp = "&" }
local function unescape(s)
  s = s:gsub("<!%[CDATA%[(.-)%]%]>", "%1")
  return (s:gsub("&(#?)([xX]?)(%w+);", function(hash, x, v)
    if hash == "" then return ENT[x .. v] end
    local n = tonumber(v, x ~= "" and 16 or 10)
    return n and n < 0x110000 and utf8.char(n) or nil
  end))
end

local function attr(attrs, name) return attrs:match("%s" .. name .. '="([^"]*)"') end

-- The first <failure> or <error> in a testcase body: kind, message, stack trace.
local function problem(body)
  for _, t in ipairs{ "failure", "error" } do
    local s, e, a = body:find("<" .. t .. "([^>]*)>")
    if s then
      local trace = a:sub(-1) == "/" and "" or (body:match("^(.-)</" .. t .. ">", e + 1) or "")
      return t, unescape(attr(a, "message") or attr(a, "type") or ""), unescape(trace)
    end
  end
end

-- File name and line of the innermost stack frame in the test class (or one of its inner
-- classes and lambdas): that is the assertion that failed.
function M.location(trace, classname)
  local outer = classname:gsub("%$.*", "")
  for frame, file, line in trace:gmatch("at%s+([^\n(]-)%(([^:()\n]+%.%a+):(%d+)%)") do
    frame = frame:gsub("^.*/", "")                 -- module prefixes: app//, java.base/
    local next_char = frame:sub(#outer + 1, #outer + 1)
    if frame:sub(1, #outer) == outer and (next_char == "." or next_char == "$") then
      return file, tonumber(line)
    end
  end
end

-- Failed tests in one JUnit XML report.
function M.parse(xml)
  local out, pos = {}, 1
  while true do
    local s, e, attrs = xml:find("<testcase(%s[^>]-)>", pos)
    if not s then break end
    pos = e + 1
    if attrs:sub(-1) ~= "/" then                   -- <testcase …/> passed
      local close = xml:find("</testcase>", pos, true)
      local body = xml:sub(pos, (close or #xml + 1) - 1)
      pos = close and close + #"</testcase>" or #xml + 1
      local kind, message, trace = problem(body)
      if kind then
        local classname = unescape(attr(attrs, "classname") or "")
        local file, line = M.location(trace, classname)
        out[#out + 1] = { name = unescape(attr(attrs, "name") or "?"), classname = classname,
                          kind = kind, message = message, file = file, line = line }
      end
    end
  end
  return out
end

local BUILD_FILES = { "pom.xml", "build.gradle.kts", "build.gradle", "settings.gradle.kts", "settings.gradle" }

-- The git repository root of dir; outside git, the outermost folder above dir with a build
-- file; else dir. Reports of every module are found from there.
function M.root(dir)
  dir = dir:gsub("/+$", "")
  local git = pom.find_up(dir, ".git")
  if git then return (git:gsub("/%.git$", "")) end
  local top, d = dir, dir
  while d and d ~= "" do
    for _, f in ipairs(BUILD_FILES) do
      if pom.exists(d .. "/" .. f) then top = d; break end
    end
    d = d:match("^(.*)/[^/]+$")
  end
  return top
end

-- shortcut: reports left from an earlier run (a test class since fixed and not re-run) are
-- listed too; compare report times with the newest one if that confuses people.
function M.failures(root)
  local r = rex.exec({ "find", root, "-name", "TEST-*.xml", "(",
                       "-path", "*/surefire-reports/*", "-o", "-path", "*/failsafe-reports/*",
                       "-o", "-path", "*/test-results/*", ")", "-not", "-path", "*/node_modules/*" })
  local paths = {}
  for p in ((r and r.ok and r.stdout) or ""):gmatch("[^\n]+") do paths[#paths + 1] = p end
  table.sort(paths)
  local all = {}
  for _, path in ipairs(paths) do
    local f = io.open(path, "r")
    if f then
      local xml = f:read("*a"); f:close()
      local module = path:match("^(.*)/target/") or path:match("^(.*)/build/test%-results/") or root
      for _, t in ipairs(M.parse(xml)) do t.module = module; all[#all + 1] = t end
    end
  end
  return all
end

local function find_one(base, pattern)
  local r = rex.exec({ "find", base, "-path", pattern, "-not", "-path", "*/build/*",
                       "-not", "-path", "*/target/*", "-not", "-path", "*/node_modules/*" })
  return r and r.ok and r.stdout:match("[^\n]+")
end

-- Source file of a failure: by package path in its module, then anywhere in the repository,
-- then by file name alone (Kotlin files need not sit in their package's folder).
function M.resolve(t, root)
  local outer = t.classname:gsub("%$.*", "")
  local pkg = outer:match("^(.*)%.[^.]+$")
  local short = outer:match("[^.]+$") or outer
  local names = t.file and { t.file } or { short .. ".kt", short .. ".java" }
  local dir = pkg and (pkg:gsub("%.", "/")) .. "/" or ""
  for _, pattern in ipairs{ "*/" .. dir, "*/" } do
    for _, base in ipairs{ t.module, root } do
      for _, n in ipairs(names) do
        local p = find_one(base, pattern .. n)
        if p then return p end
      end
    end
  end
end

-- Shell command that opens path at line: the editor option, else $VISUAL / $EDITOR.
function M.command(o, path, line)
  if o.editor then
    local parts = {}
    for i, a in ipairs(o.editor) do
      a = a:gsub("{file}", function() return path end):gsub("{line}", tostring(line or 1))
      parts[i] = q(a)
    end
    return "exec " .. table.concat(parts, " ")
  end
  -- Unquoted on purpose, so an EDITOR like "code -w" keeps its flag.
  return "exec ${VISUAL:-${EDITOR:-nano}} " .. (line and "+" .. line .. " " or "") .. q(path)
end

function M.open(o, ctx, path, line)
  local argv = { o.shell or os.getenv("SHELL") or "/bin/sh" }
  for _, a in ipairs(o.shell_args) do argv[#argv + 1] = a end
  argv[#argv + 1] = M.command(o, path, line)

  if o.editor and not o.editor_pane then
    local r, e = rex.exec(argv)
    if not (r and r.ok) then error("editor failed: " .. tostring(e or (r and r.stderr) or ""), 0) end
    return { file = path, line = line }
  end
  local split, err = rex.session.new_split{
    block_id = ctx.block_id, direction = "vertical", side = "after", focus = true,
    layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = {
      cwd = path:match("^(.*)/[^/]+$"), command = argv, exit = { on_completion = true } } } }
  if err then error(err, 0) end
  local id = split.block_ids[1]
  rex.session.set_block_label{ block_id = id, label = path:match("[^/]+$") .. o.label_suffix }
  return { block_id = id, file = path, line = line }
end

local function title(t) return (t.classname:match("[^.]+$") or t.classname) .. " › " .. t.name end

function M.run(o, ctx, args)
  local dir = args.dir or pom.block_dir(ctx.block_id) or os.getenv("HOME")
  local root = M.root(dir)
  local fails = M.failures(root)
  if #fails == 0 then error("no failed tests in the Maven or Gradle test reports under " .. root, 0) end

  local chosen
  if args.test then                         -- non-interactive: part of "Class › test"
    for _, t in ipairs(fails) do
      if (t.classname .. " › " .. t.name):find(args.test, 1, true) then chosen = t; break end
    end
    if not chosen then error("no failed test matching " .. args.test, 0) end
  elseif #fails == 1 then
    chosen = fails[1]
  else
    local items = {}
    for i, t in ipairs(fails) do
      items[i] = { id = tostring(i), title = title(t), icon = "code",
                   subtitle = (t.message:match("[^\n]*") or ""):sub(1, 120),
                   detail = t.file and (t.file .. ":" .. (t.line or "?")) or t.kind }
    end
    local id = rex.ui.pick{ title = "Failed tests", placeholder = "Filter failures", items = items }
    chosen = id and fails[tonumber(id)]
    if not chosen then return end
  end

  local path = M.resolve(chosen, root)
  if not path then error("source of " .. chosen.classname .. " not found under " .. root, 0) end
  local res = M.open(o, ctx, path, chosen.line)
  res.test = title(chosen)
  return res
end

function M.setup(opts)
  local o = {}
  for k, v in pairs(M.defaults) do o[k] = v end
  for k, v in pairs(opts or {}) do o[k] = v end

  rex.action{
    name = o.action, title = o.title, category = o.category,
    description = "Pick a failed Maven or Gradle test and open its file at the failing line.",
    keywords = "test failed failure junit surefire gradle maven kotlin java editor",
    args = { dir = "string?", test = "string?" },
    run = function(ctx, args) return M.run(o, ctx, args or {}) end,
  }
  if o.key then rex.bind(o.key, o.action) end
  return M
end

return M
