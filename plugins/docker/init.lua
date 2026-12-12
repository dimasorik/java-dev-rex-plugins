-- Docker plugin for Rex: build and run a Dockerfile, or run one or more compose files, in a split.
--
--   require("docker").setup()      -- command palette only: "Docker: …"
--
-- See README.md for every option.
local find = require("docker.find")

local M = {}

M.defaults = {
  image_action    = "docker_image",
  image_title     = "Docker: Build / Run Image…",
  compose_action  = "docker_compose",
  compose_title   = "Docker: Compose…",
  category        = "Docker",
  image_key       = false,             -- no shortcut by default; e.g. "alt+cmd+d"
  compose_key     = false,
  containers_action = "docker_containers",
  containers_title  = "Docker: Containers (stop, remove, …)",
  containers_key  = false,
  ps_action       = "docker_ps",
  ps_title        = "Docker: Show Containers",
  ps_key          = false,
  ps_split        = "right",
  ps_refresh      = 3,                 -- seconds between refreshes; false shows once and waits for Return
  image_split     = "below",           -- "below" | "right"
  compose_split   = "right",
  containers_split = "right",
  -- {ids} is replaced by the chosen container ids
  container_commands = {
    { id = "stop",    title = "Stop",                 icon = "server",   cmd = "docker stop {ids}" },
    { id = "remove",  title = "Stop and remove",      icon = "server",   cmd = "docker rm -f -v {ids}" },
    { id = "restart", title = "Restart",              icon = "clock",    cmd = "docker restart {ids}" },
    { id = "start",   title = "Start",                icon = "terminal", cmd = "docker start {ids}" },
    { id = "logs",    title = "Follow logs (first selected)", icon = "code", cmd = "docker logs -f --tail 200 {first}", keep = true },
  },
  -- keep = true: the pane waits for Return when the command ends (long-running or output to read)
  image_commands  = {
    { id = "build",     title = "Build image",              icon = "package" },
    { id = "rebuild",   title = "Rebuild image (no cache)", icon = "package" },
    { id = "run",       title = "Run image",                icon = "terminal", keep = true },
    { id = "build_run", title = "Build and run",            icon = "terminal", keep = true },
  },
  compose_commands = {
    { id = "up -d",     title = "Start in background",      icon = "terminal" },
    { id = "up",        title = "Start in foreground",      icon = "terminal", keep = true },
    { id = "down",      title = "Stop and remove",          icon = "server" },
    { id = "restart",   title = "Restart",                  icon = "clock" },
    { id = "logs -f",   title = "Follow logs",              icon = "code", keep = true },
    { id = "ps",        title = "List containers",          icon = "server", keep = true },
  },
  run_args        = "--rm -it",        -- extra `docker run` flags; exposed ports are published 1:1
  shell           = nil,               -- default $SHELL, else /bin/sh
  shell_args      = { "-lic" },
  close_after     = 5,                 -- seconds to keep the pane after success; false keeps it open
  wait_on_failure = true,
  label_suffix    = "-docker",
}

local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local function by_id(list, id)
  for _, c in ipairs(list) do if c.id == id then return c end end
end

local function base_dir(ctx, args)
  return args.dir or find.block_dir(ctx.block_id) or os.getenv("HOME")
end

local function pick_command(title, list, given)
  local items = {}
  for _, c in ipairs(list) do items[#items + 1] = { id = c.id, title = c.title, icon = c.icon, detail = c.id } end
  local id = given or rex.ui.pick{ title = title, placeholder = "Pick or type a command",
                                   items = items, allow_other = true }
  if type(id) == "table" then id = id.text end
  if not id or id == "" then return nil end
  return id, by_id(list, id) or {}
end

-- Shell script run in the split. Prints `[docker-exit=N]` last, so people and agents can
-- read the result even after the pane has closed itself.
function M.script(o, cmd, keep)
  local s = cmd .. '; s=$?; echo; echo "[docker-exit=$s]"; '
  if keep then
    s = s .. 'printf "Press Return to close."; read -r _; '
  elseif o.close_after ~= false then
    local on_fail = o.wait_on_failure and 'printf "Failed. Press Return to close."; read -r _' or ':'
    s = s .. ('if [ $s -eq 0 ]; then sleep %d; else %s; fi; '):format(tonumber(o.close_after) or 0, on_fail)
  end
  return s .. "exit $s"
end

local function open_split(o, ctx, side, dir, label, script, stay, focus)
  local argv = { o.shell or os.getenv("SHELL") or "/bin/sh" }
  for _, a in ipairs(o.shell_args) do argv[#argv + 1] = a end
  argv[#argv + 1] = script
  local split, err = rex.session.new_split{
    anchor_id = ctx.block_id, direction = side == "right" and "horizontal" or "vertical",
    side = "after", focus = focus or false,
    layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = {
      cwd = dir, command = argv, exit = { on_completion = not stay } } } }
  if err then error(err, 0) end
  local id = split.block_ids[1]
  rex.session.set_block_label{ block_id = id, label = label .. o.label_suffix }
  return id
end

-- Dockerfile -----------------------------------------------------------------

local function pick_dockerfile(ctx, args)
  local dir = base_dir(ctx, args)
  local files = find.dockerfiles(dir)
  if #files == 0 then error("no Dockerfile in or below " .. dir, 0) end
  if args.dockerfile then
    for _, f in ipairs(files) do
      if f == args.dockerfile or find.rel(f, dir) == args.dockerfile then return f end
    end
    error("no Dockerfile " .. args.dockerfile .. " under " .. dir, 0)
  end
  if #files == 1 then return files[1] end
  local items = {}
  for _, f in ipairs(files) do
    items[#items + 1] = { id = f, title = find.rel(f, dir), subtitle = find.image_name(f), icon = "package" }
  end
  return rex.ui.pick{ title = "Dockerfile", placeholder = "Filter Dockerfiles", items = items }
end

-- Publishes every port the image exposes on the same host port (8080/tcp -> -p 8080:8080/tcp).
local function run_cmd(o, image)
  -- positional parameters rather than a string, so zsh (which doesn't word-split) works too
  return ('set --; for e in $(docker image inspect -f %s %s); do set -- "$@" -p "${e%%/*}:$e"; done; '
          .. 'echo "docker run %s $* %s"; docker run %s "$@" %s')
    :format(q("{{range $k, $_ := .Config.ExposedPorts}}{{$k}} {{end}}"), q(image),
            o.run_args, image, o.run_args, q(image))
end

function M.image(o, ctx, args)
  local file = pick_dockerfile(ctx, args)
  if not file then return end
  local dir, image = find.dirname(file), args.image or find.image_name(file)
  local id, c = pick_command("Docker: " .. image, o.image_commands, args.command)
  if not id then return end

  local build = ("docker build -f %s -t %s ."):format(q(file), q(image))
  local cmd
  if id == "build" then cmd = build
  elseif id == "rebuild" then cmd = build:gsub("^docker build", "docker build --no-cache --pull")
  elseif id == "run" then cmd = run_cmd(o, image)
  elseif id == "build_run" then cmd = build .. " && { " .. run_cmd(o, image) .. "; }"
  else cmd = "docker " .. id end                         -- typed: e.g. "image rm myimg"

  local keep = c.keep or o.close_after == false
  local block = open_split(o, ctx, o.image_split, dir, find.basename(dir), M.script(o, cmd, c.keep), keep)
  return { block_id = block, dockerfile = file, image = image, dir = dir, command = cmd }
end

-- Compose --------------------------------------------------------------------

local function split_list(s)
  local t = {}
  for v in s:gmatch("[^,]+") do t[#t + 1] = v:match("^%s*(.-)%s*$") end
  return t
end

local function pick_compose(ctx, args)
  local dir = base_dir(ctx, args)
  local files = find.compose_files(dir)
  if #files == 0 then error("no docker-compose*.yml / compose*.yml in or below " .. dir, 0) end
  if args.files then
    local chosen = {}
    for _, want in ipairs(split_list(args.files)) do
      local hit
      for _, f in ipairs(files) do
        if f == want or find.rel(f, dir) == want then hit = f end
      end
      if not hit then error("no compose file " .. want .. " under " .. dir, 0) end
      chosen[#chosen + 1] = hit
    end
    return chosen
  end
  if #files == 1 then return files end
  local items = {}
  for _, f in ipairs(files) do
    items[#items + 1] = { id = f, title = find.rel(f, dir), icon = "document" }
  end
  local chosen = rex.ui.pick{ title = "Compose files", placeholder = "Choose one or more files",
                              items = items, multiple = true }
  if type(chosen) == "string" then chosen = { chosen } end
  return chosen
end

function M.compose(o, ctx, args)
  local files = pick_compose(ctx, args)
  if not files or #files == 0 then return end
  -- compose uses the first file's directory as project directory (and reads its .env)
  local dir = find.dirname(files[1])
  local names = {}
  for _, f in ipairs(files) do names[#names + 1] = find.rel(f, dir) end
  local id, c = pick_command("Compose: " .. table.concat(names, " + "), o.compose_commands, args.command)
  if not id then return end

  local cmd = "docker compose"
  for _, n in ipairs(names) do cmd = cmd .. " -f " .. q(n) end
  cmd = cmd .. " " .. id
  local keep = c.keep or o.close_after == false
  local block = open_split(o, ctx, o.compose_split, dir, find.basename(dir),
                           "echo " .. q(cmd) .. "; " .. M.script(o, cmd, c.keep), keep)
  return { block_id = block, files = files, dir = dir, command = cmd }
end

-- Containers -----------------------------------------------------------------

local function pick_containers(args)
  local list = find.containers()
  if #list == 0 then error("no containers on this machine", 0) end
  local ids, names = {}, {}
  local function add(c) if not names[c.id] then ids[#ids + 1] = c.id; names[c.id] = c.name end end

  if args.containers then                -- non-interactive: names, ids, project:<name>, testcontainers, all
    for _, want in ipairs(split_list(args.containers)) do
      local hit = false
      for _, c in ipairs(list) do
        if want == "all" or c.name == want or c.id:sub(1, #want) == want
           or want == "project:" .. (c.project or "") or (want == "testcontainers" and c.testcontainers) then
          add(c); hit = true
        end
      end
      if not hit then error("no container " .. want, 0) end
    end
    return ids, names
  end

  local items, groups, order = {}, {}, {}
  for _, c in ipairs(list) do
    local g = c.project and ("project:" .. c.project) or (c.testcontainers and "testcontainers")
    if g then
      if not groups[g] then groups[g] = { n = 0, up = 0 }; order[#order + 1] = g end
      groups[g].n = groups[g].n + 1
      if c.state == "running" then groups[g].up = groups[g].up + 1 end
    end
  end
  for _, g in ipairs(order) do
    items[#items + 1] = { id = g, icon = "folder",
      title = g == "testcontainers" and "All Testcontainers" or ("Compose project " .. g:sub(9)),
      subtitle = groups[g].n .. " containers", detail = groups[g].up .. " running" }
  end
  for _, c in ipairs(list) do
    local sub = c.image
    local ports = find.short_ports(c.ports)
    if ports ~= "" then sub = sub .. "  ·  " .. ports end
    sub = sub .. "  ·  " .. c.status
    items[#items + 1] = { id = c.id, title = c.name, subtitle = sub, detail = c.state,
                          icon = c.state == "running" and "package" or "document" }
  end

  local chosen = rex.ui.pick{ title = "Containers", placeholder = "Choose containers or groups",
                              items = items, multiple = true }
  if type(chosen) == "string" then chosen = { chosen } end
  if not chosen then return nil end
  local want = {}
  for _, id in ipairs(chosen) do want[id] = true end
  for _, c in ipairs(list) do
    if want[c.id] or (c.project and want["project:" .. c.project])
       or (c.testcontainers and want.testcontainers) then add(c) end
  end
  return ids, names
end

function M.containers(o, ctx, args)
  local ids, names = pick_containers(args)
  if not ids or #ids == 0 then return end
  local shown = {}
  for _, id in ipairs(ids) do shown[#shown + 1] = names[id] end
  local title = #ids == 1 and shown[1] or (#ids .. " containers")
  local id, c = pick_command(title, o.container_commands, args.command)
  if not id then return end

  local template = c.cmd or ("docker " .. id .. " {ids}")  -- typed: e.g. "pause"
  local cmd = template:gsub("{ids}", table.concat(ids, " ")):gsub("{first}", ids[1])
  local keep = c.keep or o.close_after == false
  local script = "echo " .. q("Containers: " .. table.concat(shown, ", ")) .. "; echo " .. q("$ " .. cmd)
                 .. "; " .. M.script(o, cmd, c.keep)
  local block = open_split(o, ctx, o.containers_split, os.getenv("HOME"), title, script, keep)
  return { block_id = block, containers = shown, ids = ids, command = cmd }
end

-- Read-only view ---------------------------------------------------------------

-- Groups containers by compose project / Testcontainers / other, running first, colours the state.
local PS_AWK = [==[
BEGIN { FS = "\t"; G = "\033[32m"; R = "\033[31m"; Y = "\033[33m"; D = "\033[2m"; B = "\033[1m"; X = "\033[0m" }
function ports(p,   out, s, seen) {
  out = ""
  while (match(p, /:[0-9]+->[0-9]+/)) {
    s = substr(p, RSTART + 1, RLENGTH - 1); sub(/->/, "→", s); p = substr(p, RSTART + RLENGTH)
    if (!(s in seen)) { seen[s] = 1; out = out (out == "" ? "" : " ") s }
  }
  return out
}
{
  g = $1 != "" ? "1Compose project " $1 : ($2 == "true" ? "2Testcontainers" : "3Other")
  if (!(g in cnt)) { groups[++ng] = g; cnt[g] = 0; up[g] = 0 }
  st = $3; c = D
  if (st == "running") { c = ($6 ~ /unhealthy/) ? R : ($6 ~ /starting/ ? Y : G); up[g]++; total_up++ }
  else if (st == "exited") { c = ($6 ~ /^Exited \(0\)/) ? D : R }
  else if (st == "dead") c = R
  else if (st == "restarting" || st == "paused") c = Y
  label = st; if ($6 ~ /\(unhealthy\)/) label = "unhealthy"; else if ($6 ~ /\(healthy\)/) label = "healthy"
  if (st == "exited" && match($6, /\([0-9]+\)/)) label = "exited" substr($6, RSTART, RLENGTH)
  status = $6; gsub(/ \((un)?healthy\)| \(health: [a-z]+\)/, "", status); sub(/^Exited \([0-9]+\) /, "", status)
  rest = sprintf("%-24s %-13s %-17s ", substr($4, 1, 24), ports($7), status)
  rest = rest D $5 X
  room = (w > 30 ? w : 100) - 16 + length(D X)   # 16 = visible width of "  ● <state> "
  if (length(rest) > room) rest = substr(rest, 1, room - length(X) - 1) "…" X
  row = sprintf("  %s● %-11s%s %s", c, label, X, rest)
  cnt[g]++; rows[g, cnt[g]] = row; run[g, cnt[g]] = (st == "running"); total++
}
END {
  for (i = 2; i <= ng; i++) { k = groups[i]; for (j = i - 1; j > 0 && groups[j] > k; j--) groups[j + 1] = groups[j]; groups[j + 1] = k }
  printf "%s%d containers, %d running%s   %s%s%s\n", B, total, total_up, X, D, stamp, X
  if (total == 0) print "\n  No containers."
  for (i = 1; i <= ng; i++) {
    g = groups[i]; printf "\n%s%s%s  %s%d/%d running%s\n", B, substr(g, 2), X, D, up[g], cnt[g], X
    for (pass = 1; pass >= 0; pass--) for (j = 1; j <= cnt[g]; j++) if (run[g, j] == pass) print rows[g, j]
  }
}
]==]

function M.ps_script(o)
  local fmt = table.concat({ '{{.Label "com.docker.compose.project"}}', '{{.Label "org.testcontainers"}}',
    "{{.State}}", "{{.Names}}", "{{.Image}}", "{{.Status}}", "{{.Ports}}" }, "\t")
  local once = ("out=$(docker ps -a --format %s 2>&1 | sort | awk -v stamp=\"$1\" -v w=\"$(tput cols 2>/dev/null)\" %s); ")
    :format(q(fmt), q(PS_AWK))
  if o.ps_refresh then
    return ('while :; do set -- "updated $(date +%%H:%%M:%%S), every %ds"; %s'
            .. 'printf "\\033[H\\033[2J%%s\\n\\n\\033[1mPress Return to close.\\033[0m " "$out"; '
            .. 'if read -r -t %d _; then break; fi; done')
      :format(o.ps_refresh, once, o.ps_refresh)
  end
  return 'set -- "$(date +%H:%M:%S)"; ' .. once .. 'printf "%s\\n\\n" "$out"; printf "Press Return to close."; read -r _'
end

function M.ps(o, ctx)
  local block = open_split(o, ctx, o.ps_split, os.getenv("HOME"), "containers", M.ps_script(o), false, true)
  return { block_id = block }
end

function M.setup(opts)
  local o = {}
  for k, v in pairs(M.defaults) do o[k] = v end
  for k, v in pairs(opts or {}) do o[k] = v end

  rex.action{
    name = o.image_action, title = o.image_title, category = o.category,
    description = "Build, rebuild or run a Dockerfile in or below the focused pane's directory.",
    keywords = "docker image build rebuild run container dockerfile",
    args = { dir = "string?", dockerfile = "string?", image = "string?", command = "string?" },
    run = function(ctx, args) return M.image(o, ctx, args or {}) end,
  }
  rex.action{
    name = o.compose_action, title = o.compose_title, category = o.category,
    description = "Run docker compose with one or more compose files in or below the focused pane's directory.",
    keywords = "docker compose up down logs ps restart",
    args = { dir = "string?", files = "string?", command = "string?" },
    run = function(ctx, args) return M.compose(o, ctx, args or {}) end,
  }
  rex.action{
    name = o.containers_action, title = o.containers_title, category = o.category,
    description = "List every container on this machine and stop, remove, restart or start the chosen ones.",
    keywords = "docker containers ps stop remove rm kill delete restart testcontainers",
    args = { containers = "string?", command = "string?" },
    run = function(ctx, args) return M.containers(o, ctx, args or {}) end,
  }
  rex.action{
    name = o.ps_action, title = o.ps_title, category = o.category,
    description = "Show every container on this machine, grouped by compose project and Testcontainers, with its state.",
    keywords = "docker containers ps list show view status running testcontainers",
    run = function(ctx) return M.ps(o, ctx) end,
  }
  if o.ps_key then rex.bind(o.ps_key, o.ps_action) end
  if o.containers_key then rex.bind(o.containers_key, o.containers_action) end
  if o.image_key then rex.bind(o.image_key, o.image_action) end
  if o.compose_key then rex.bind(o.compose_key, o.compose_action) end
  return M
end

return M
