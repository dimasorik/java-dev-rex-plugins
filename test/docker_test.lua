local H = require("helper")
local T = {}

T["find.short_ports keeps each host→container pair once"] = function()
  H.fresh("docker.find")
  local find = require("docker.find")
  H.eq(find.short_ports("0.0.0.0:50666->4566/tcp, [::]:50666->4566/tcp, 0.0.0.0:8080->80/tcp"),
       "50666→4566 8080→80", "ports")
  H.eq(find.short_ports(""), "", "no ports")
end

T["find.rel and find.basename"] = function()
  local find = require("docker.find")
  H.eq(find.rel("/a/b-c/Dockerfile", "/a/b-c"), "Dockerfile", "rel with a pattern character")
  H.eq(find.rel("/a/b", "/a/b"), ".", "rel of the base itself")
  H.eq(find.basename("/a/b/Dockerfile"), "Dockerfile", "basename")
end

T["find.image_name takes the compose image, else the folder name"] = function()
  H.fake_rex(); H.fresh("docker.find")
  local find = require("docker.find")
  local d = H.tempdir()
  H.write(d .. "/api/Dockerfile", "FROM scratch\n")
  H.write(d .. "/api/compose.yaml", [[
services:
  db:
    image: postgres:17
  api:
    build: .
    image: "dev.example/payments-api:demo"
]])
  H.eq(find.image_name(d .. "/api/Dockerfile"), "dev.example/payments-api:demo", "compose image")
  H.write(d .. "/My Service/Dockerfile", "FROM scratch\n")
  H.eq(find.image_name(d .. "/My Service/Dockerfile"), "my-service", "folder name")
end

T["find.dockerfiles and compose_files skip node_modules and target"] = function()
  H.fake_rex(); H.fresh("docker.find")
  local find = require("docker.find")
  local d = H.tempdir()
  H.write(d .. "/Dockerfile", "")
  H.write(d .. "/web/web.Dockerfile", "")
  H.write(d .. "/node_modules/x/Dockerfile", "")
  H.write(d .. "/compose.yaml", "")
  H.write(d .. "/target/docker-compose.yml", "")
  H.eq(#find.dockerfiles(d), 2, "Dockerfiles")
  H.eq(#find.compose_files(d), 1, "compose files")
end

T["find.containers parses docker ps, running first"] = function()
  local r = H.fake_rex(); H.fresh("docker.find")
  local find = require("docker.find")
  r.exec = function(argv)
    H.eq(argv[2], "ps", "docker ps")
    return { ok = true, stderr = "", stdout =
      "1\tzeta\tnginx\texited\tExited (0)\t\t\t\n" ..
      "2\tdb\tpostgres:17\trunning\tUp 1m\t0.0.0.0:5432->5432/tcp\tshop\t\n" ..
      "3\tryuk\ttestcontainers/ryuk\trunning\tUp\t\t\ttrue\n" }
  end
  local list = find.containers()
  H.eq(#list, 3, "containers")
  H.eq(list[1].name .. "," .. list[2].name .. "," .. list[3].name, "db,ryuk,zeta", "order")
  H.eq(list[1].project, "shop", "compose project")
  H.eq(list[2].testcontainers, true, "testcontainers label")
  H.eq(list[3].project, nil, "no project")
end

T["docker setup registers four actions and binds only keys that are set"] = function()
  local r = H.fake_rex(); H.fresh("docker", "docker.find")
  require("docker").setup{ ps_key = "alt+cmd+p" }
  for _, name in ipairs{ "docker_image", "docker_compose", "docker_containers", "docker_ps" } do
    H.eq(type(r.actions[name]), "table", name)
  end
  H.eq(r.binds["alt+cmd+p"], "docker_ps", "ps key")
  local n = 0; for _ in pairs(r.binds) do n = n + 1 end
  H.eq(n, 1, "one key bound")
end

T["docker builds the image from the Dockerfile's folder"] = function()
  local r = H.fake_rex(); H.fresh("docker", "docker.find")
  local d = H.tempdir()
  H.write(d .. "/api/Dockerfile", "FROM scratch\n")
  require("docker").setup()
  local res = r.actions.docker_image.run({ block_id = "me" }, { dir = d, command = "build_run" })
  H.eq(res.image, "api", "image name")
  H.has(res.command, "docker build -f '" .. d .. "/api/Dockerfile' -t 'api' .", "build command")
  H.has(res.command, "docker run --rm -it", "run command")
  local opts = r.splits[1].layout.options
  H.eq(opts.cwd, d .. "/api", "cwd")
  H.eq(H.valid_sh(opts.command[#opts.command]), true, "valid shell")
  H.eq(r.labels["block-1"], "api-docker", "pane label")
end

T["docker ps script is valid shell, refreshing or not"] = function()
  H.fake_rex(); H.fresh("docker", "docker.find")
  local docker = require("docker")
  H.eq(H.valid_sh(docker.ps_script{ ps_refresh = 3 }), true, "refreshing")
  H.eq(H.valid_sh(docker.ps_script{ ps_refresh = false }), true, "once")
end

return T
