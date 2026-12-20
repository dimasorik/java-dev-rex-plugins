-- Gradle plugin for Rex: run a task for the Gradle project of the focused pane in a split.
--
--   require("gradle").setup()                          -- defaults, Alt+Cmd+G
--   require("gradle").setup{ key = "cmd+shift+g", jdk = "sdkman", close_after = false }
--
-- Reuses the Maven plugin's JDK selection and folder helpers. See README.md for every option.
local pom = require("maven.pom")
local jdk = require("maven.jdk")

local M = {}

M.defaults = {
  action       = "gradle_run",
  title        = "Gradle: Run Task…",
  category     = "Gradle",
  key          = "alt+cmd+g",           -- false: don't bind a key
  tasks        = {
    { id = "build",           title = "Build + tests",     icon = "package" },
    { id = "build -x test",   title = "Build, skip tests", icon = "package" },
    { id = "test",            title = "Tests only",        icon = "code" },
    { id = "clean build",     title = "Clean build",       icon = "package" },
    { id = "bootRun",         title = "Run Spring Boot app", icon = "server" },
  },
  jdk          = "auto",                -- same values as the Maven plugin
  java_version = nil,
  shell        = nil,                   -- default $SHELL, else /bin/sh
  shell_args   = { "-lic" },
  wrapper      = true,                  -- prefer ./gradlew from the project or a parent (up to the git root)
  close_after  = 5,                     -- seconds to keep the pane after success; false keeps it open
  wait_on_failure = true,
  label_suffix = "-gradle",
}

local BUILD_FILES = { "build.gradle.kts", "build.gradle", "settings.gradle.kts", "settings.gradle" }

local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local function is_project(d)
  for _, f in ipairs(BUILD_FILES) do if pom.exists(d .. "/" .. f) then return true end end
  return false
end

-- Gradle project folders: dir or the nearest parent with a build file (Gradle itself finds the
-- root from there, so a subproject runs its own tasks); else up to two levels below dir.
function M.find_projects(dir)
  local d = dir:gsub("/+$", "")
  while d and d ~= "" do
    if is_project(d) then return { d } end
    if pom.exists(d .. "/.git") then break end
    d = d:match("^(.*)/[^/]+$")
  end
  local r = rex.exec({ "find", dir, "-mindepth", "2", "-maxdepth", "3", "(",
                       "-name", "build.gradle", "-o", "-name", "build.gradle.kts", ")",
                       "-not", "-path", "*/build/*", "-not", "-path", "*/node_modules/*" })
  local found, seen = {}, {}
  for path in ((r and r.ok and r.stdout) or ""):gmatch("[^\n]+") do
    local p = path:gsub("/[^/]+$", "")
    if not seen[p] then seen[p] = true; found[#found + 1] = p end
  end
  table.sort(found)
  return found
end

-- Shell script run in the split; prints `[gradle-exit=N]` last, like the Maven plugin.
function M.script(o, gradle, task)
  local keep = o.close_after == false
  local s = jdk.snippet(o.jdk, o.java_version)
         .. 'echo "JAVA_HOME=${JAVA_HOME:-<unset>}"; '
         .. gradle .. " " .. task .. '; s=$?; echo "[gradle-exit=$s]"; '
  if not keep then
    local on_fail = o.wait_on_failure and 'printf "Build failed. Press Return to close."; read -r _' or ':'
    s = s .. ('if [ $s -eq 0 ]; then sleep %d; else %s; fi; '):format(tonumber(o.close_after) or 0, on_fail)
  end
  return s .. "exit $s", keep
end

function M.run(o, ctx, args)
  local dir = args.dir or pom.block_dir(ctx.block_id) or os.getenv("HOME")
  local projects = M.find_projects(dir)
  if #projects == 0 then error("no Gradle build file in, above or below " .. dir, 0) end
  local project = projects[1]
  if #projects > 1 then
    local items = {}
    for _, p in ipairs(projects) do
      items[#items + 1] = { id = p, title = p:match("[^/]+$"), subtitle = p, icon = "package" }
    end
    project = rex.ui.pick{ title = "Gradle project", placeholder = "Filter projects", items = items }
    if not project then return end
  end
  local name = project:match("[^/]+$")

  local task = args.task or rex.ui.pick{
    title = "Task for " .. name, placeholder = "Pick or type a task",
    items = o.tasks, allow_other = true }
  if type(task) == "table" then task = task.text end
  if not task or task == "" then return end

  local wrapper = o.wrapper and pom.find_up(project, "gradlew")
  local gradle = wrapper and q(wrapper) or "command gradle"
  local script, keep = M.script(o, gradle, task)
  local argv = { o.shell or os.getenv("SHELL") or "/bin/sh" }
  for _, a in ipairs(o.shell_args) do argv[#argv + 1] = a end
  argv[#argv + 1] = script

  local split, err = rex.session.new_split{
    block_id = ctx.block_id, direction = "vertical", side = "after", focus = false,
    layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = {
      cwd = project, command = argv, exit = { on_completion = not keep } } } }
  if err then error(err, 0) end
  local id = split.block_ids[1]
  rex.session.set_block_label{ block_id = id, label = name .. o.label_suffix }
  return { block_id = id, project = name, dir = project, command = gradle .. " " .. task }
end

function M.setup(opts)
  local o = {}
  for k, v in pairs(M.defaults) do o[k] = v end
  for k, v in pairs(opts or {}) do o[k] = v end

  rex.action{
    name = o.action, title = o.title, category = o.category,
    description = "Run a Gradle task for the project of the focused pane in a split.",
    keywords = "gradle gradlew build test java kotlin",
    args = { dir = "string?", task = "string?" },
    run = function(ctx, args) return M.run(o, ctx, args or {}) end,
  }
  if o.key then rex.bind(o.key, o.action) end
  return M
end

return M
