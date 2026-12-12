-- Docker file discovery: Dockerfiles and compose files near a directory, and image names.
local M = {}

local PRUNE = { "*/node_modules/*", "*/target/*", "*/.git/*", "*/build/*" }

-- Files at most `depth` levels below dir (1 = dir itself) whose name matches one of `names`.
function M.find(dir, names, depth)
  local argv = { "find", dir, "-mindepth", "1", "-maxdepth", tostring(depth or 3), "-type", "f", "(" }
  for i, n in ipairs(names) do
    if i > 1 then argv[#argv + 1] = "-o" end
    argv[#argv + 1] = "-name"; argv[#argv + 1] = n
  end
  argv[#argv + 1] = ")"
  for _, p in ipairs(PRUNE) do
    argv[#argv + 1] = "-not"; argv[#argv + 1] = "-path"; argv[#argv + 1] = p
  end
  local r = rex.exec(argv)
  if not r or not r.ok then return {} end
  local found = {}
  for path in r.stdout:gmatch("[^\n]+") do found[#found + 1] = path end
  table.sort(found)
  return found
end

function M.dockerfiles(dir)
  return M.find(dir, { "Dockerfile", "Dockerfile.*", "*.Dockerfile", "Containerfile" })
end

function M.compose_files(dir)
  return M.find(dir, { "docker-compose*.yml", "docker-compose*.yaml", "compose*.yml", "compose*.yaml" })
end

function M.dirname(path) return (path:match("^(.*)/[^/]+$")) or "." end
function M.basename(path) return (path:match("([^/]+)$")) or path end

function M.rel(path, base)
  local r = path:gsub("^" .. base:gsub("%p", "%%%0") .. "/?", "")
  return r == "" and "." or r
end

-- Image of the first compose service in `dir` that has both `build:` and a literal `image:`.
-- A light line scan, not a YAML parser: services are the keys one level under `services:`.
local function compose_image(dir)
  for _, file in ipairs(M.find(dir, { "docker-compose*.yml", "docker-compose*.yaml",
                                      "compose*.yml", "compose*.yaml" }, 1)) do
    local f = io.open(file, "r")
    if f then
      local in_services, svc_indent, image, build = false, nil, nil, false
      local function done() return build and image and not image:find("%$") and image end
      for line in f:lines() do
        local indent, key, val = line:match("^(%s*)([%w_.-]+):%s*(.-)%s*$")
        if key and not line:match("^%s*#") then
          if #indent == 0 then
            if done() then f:close(); return image end
            in_services, svc_indent, image, build = key == "services", nil, nil, false
          elseif in_services then
            svc_indent = svc_indent or #indent
            if #indent == svc_indent then          -- next service
              if done() then f:close(); return image end
              image, build = nil, false
            elseif key == "image" then image = val:gsub("^[\"']", ""):gsub("[\"']$", "")
            elseif key == "build" then build = true end
          end
        end
      end
      f:close()
      if done() then return image end
    end
  end
end

-- Image name for a Dockerfile: from a compose file next to it, else its folder name.
function M.image_name(dockerfile)
  local dir = M.dirname(dockerfile)
  local img = compose_image(dir)
  if img then return img end
  local name = M.basename(dir):lower():gsub("[^a-z0-9._-]", "-"):gsub("^[^a-z0-9]+", "")
  return name ~= "" and name or "app"
end

-- `docker` for rex.exec: a GUI-started Rex may not have /usr/local/bin or Homebrew on its PATH.
local DOCKER = { "docker", "/usr/local/bin/docker", "/opt/homebrew/bin/docker",
                 os.getenv("HOME") .. "/.docker/bin/docker" }
function M.docker(args)
  local err
  for _, bin in ipairs(DOCKER) do
    local argv = { bin }
    for _, a in ipairs(args) do argv[#argv + 1] = a end
    local r, e = rex.exec(argv, { timeout = 20 })
    if r then return r end
    err = e
  end
  return nil, err or "docker not found"
end

-- Every container on the machine, running ones first.
function M.containers()
  local r, err = M.docker{ "ps", "-a", "--format", table.concat({ "{{.ID}}", "{{.Names}}", "{{.Image}}",
    "{{.State}}", "{{.Status}}", "{{.Ports}}", '{{.Label "com.docker.compose.project"}}',
    '{{.Label "org.testcontainers"}}' }, "\t") }
  if not r then error(err, 0) end
  if not r.ok then error("docker ps: " .. (r.stderr ~= "" and r.stderr or r.stdout), 0) end
  local list = {}
  for line in r.stdout:gmatch("[^\n]+") do
    local f, i = {}, 0
    for v in (line .. "\t"):gmatch("(.-)\t") do i = i + 1; f[i] = v end
    list[#list + 1] = { id = f[1], name = f[2], image = f[3], state = f[4], status = f[5],
      ports = f[6] or "", project = f[7] ~= "" and f[7] or nil, testcontainers = f[8] == "true" }
  end
  table.sort(list, function(a, b)
    local ra, rb = a.state == "running", b.state == "running"
    if ra ~= rb then return ra end
    return a.name < b.name
  end)
  return list
end

-- "0.0.0.0:50666->4566/tcp, [::]:50666->4566/tcp" -> "50666→4566"
function M.short_ports(ports)
  local seen, out = {}, {}
  for host, cont in ports:gmatch(":(%d+)%->(%d+)") do
    local p = host .. "→" .. cont
    if not seen[p] then seen[p] = true; out[#out + 1] = p end
  end
  return table.concat(out, " ")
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
