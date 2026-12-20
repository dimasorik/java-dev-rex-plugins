-- Maven plugin for Rex: pick a Maven project near the focused pane and run a goal in a split.
--
--   require("maven").setup()                          -- defaults, Alt+Cmd+M
--   require("maven").setup{ key = "cmd+shift+b", jdk = "sdkman", close_after = false }
--
-- See README.md for every option.
local pom = require("maven.pom")
local jdk = require("maven.jdk")

local M = {}

M.defaults = {
  action       = "mvn_build",          -- action name for rex.bind / rex do
  title        = "Maven: Build Project…",
  category     = "Maven",
  key          = "alt+cmd+m",          -- false: don't bind a key
  goals        = {
    { id = "clean verify",              title = "Full build + tests", icon = "package" },
    { id = "clean verify -DskipTests",  title = "Build, skip tests",  icon = "package" },
    { id = "clean install -DskipTests", title = "Install to ~/.m2",   icon = "package" },
    { id = "test",                      title = "Unit tests only",    icon = "code" },
    { id = "spring-boot:run",           title = "Run Spring Boot app", icon = "server" },
  },
  jdk          = "auto",               -- "auto" | "mise" | "asdf" | "sdkman" | "jenv" | "java_home" | list | false
  java_version = nil,                  -- for jdk = "java_home", e.g. "21"
  shell        = nil,                  -- default $SHELL, else /bin/sh
  shell_args   = { "-lic" },           -- login + interactive, so your rc file sets PATH and env
  wrapper      = true,                 -- prefer ./mvnw from the project or a parent (up to the git root)
  close_after  = 5,                    -- seconds to keep the pane after success; false keeps it open
  wait_on_failure = true,              -- on failure, keep the pane until Return is pressed
  label_suffix = "-mvn",
}

local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local function rel(dir, base)
  local r = dir:gsub("^" .. base:gsub("%p", "%%%0") .. "/?", "")
  return r == "" and "." or r
end

local function pick_project(ctx, args)
  local dir = args.dir or pom.block_dir(ctx.block_id) or os.getenv("HOME")
  local projects = pom.find_projects(dir)
  if #projects == 0 then error("no pom.xml in or below " .. dir, 0) end

  if args.project then                      -- non-interactive: artifactId or relative path
    for _, p in ipairs(projects) do
      if p.artifactId == args.project or rel(p.dir, dir) == args.project then return p end
    end
    error("no project " .. args.project .. " under " .. dir, 0)
  end
  if #projects == 1 then return projects[1] end

  local items, by_dir = {}, {}
  for _, p in ipairs(projects) do
    by_dir[p.dir] = p
    local sub = (p.groupId or "?") .. ":" .. p.artifactId .. "  ·  " .. rel(p.dir, dir)
    if #p.modules > 0 then sub = sub .. "  ·  modules: " .. table.concat(p.modules, ", ") end
    items[#items + 1] = {
      id = p.dir, title = p.name or p.artifactId, subtitle = sub,
      detail = p.packaging, icon = p.packaging == "pom" and "folder" or "package",
    }
  end
  local chosen = rex.ui.pick{ title = "Maven project", placeholder = "Filter projects", items = items }
  return chosen and by_dir[chosen]
end

-- Shell script run in the split. Prints JAVA_HOME first and `[mvn-exit=N]` last, so
-- people and agents can read the result even after the pane has closed itself.
function M.script(o, mvn, goal)
  local keep = o.close_after == false
  local s = jdk.snippet(o.jdk, o.java_version)
         .. 'echo "JAVA_HOME=${JAVA_HOME:-<unset>}"; '
         .. mvn .. " " .. goal .. '; s=$?; echo "[mvn-exit=$s]"; '
  if not keep then
    local on_fail = o.wait_on_failure and 'printf "Build failed. Press Return to close."; read -r _' or ':'
    s = s .. ('if [ $s -eq 0 ]; then sleep %d; else %s; fi; '):format(tonumber(o.close_after) or 0, on_fail)
  end
  return s .. "exit $s", keep
end

function M.run(o, ctx, args)
  local p = pick_project(ctx, args)
  if not p then return end

  local goal = args.goal or rex.ui.pick{
    title = "Goal for " .. p.artifactId, placeholder = "Pick or type a goal",
    items = o.goals, allow_other = true }
  if type(goal) == "table" then goal = goal.text end
  if not goal or goal == "" then return end

  local wrapper = o.wrapper and pom.find_up(p.dir, "mvnw")
  local mvn = wrapper and q(wrapper) or "command mvn"   -- `command` skips aliases like oh-my-zsh's
  local script, keep = M.script(o, mvn, goal)
  local argv = { o.shell or os.getenv("SHELL") or "/bin/sh" }
  for _, a in ipairs(o.shell_args) do argv[#argv + 1] = a end
  argv[#argv + 1] = script

  local split, err = rex.session.new_split{
    block_id = ctx.block_id, direction = "vertical", side = "after", focus = false,
    layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = {
      cwd = p.dir, command = argv, exit = { on_completion = not keep } } } }
  if err then error(err, 0) end
  local id = split.block_ids[1]
  rex.session.set_block_label{ block_id = id, label = p.artifactId .. o.label_suffix }
  return { block_id = id, project = p.artifactId, dir = p.dir, command = mvn .. " " .. goal }
end

function M.setup(opts)
  local o = {}
  for k, v in pairs(M.defaults) do o[k] = v end
  for k, v in pairs(opts or {}) do o[k] = v end

  rex.action{
    name = o.action, title = o.title, category = o.category,
    description = "Pick a Maven project in or below the focused pane's directory and run a goal in a split.",
    keywords = "mvn maven build test verify install java",
    args = { dir = "string?", project = "string?", goal = "string?" },
    run = function(ctx, args) return M.run(o, ctx, args or {}) end,
  }
  if o.key then rex.bind(o.key, o.action) end
  return M
end

return M
