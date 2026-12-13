# Docker plugin for Rex

Build and run Docker images, and run one or more compose files, from
[Rex](https://www.superlogical.com/rex) without leaving the pane you are working in. Open the
command palette (**Cmd+Shift+P**), type *docker*, and pick an action. Image commands run in a
split below the focused pane, and compose commands in a split to its right.

![Pick Compose from the command palette, choose a command, and docker compose runs in a split](../../images/docker-demo.gif)

## What it does

- **Finds files near you.** It looks in the focused pane's directory and up to two levels below
  it, skipping `node_modules`, `target`, `build` and `.git`. With one match it skips the picker.
  - Dockerfiles: `Dockerfile`, `Dockerfile.*`, `*.Dockerfile`, `Containerfile`.
  - Compose files: `docker-compose*.yml|yaml`, `compose*.yml|yaml`.
- **Names the image for you.** If a compose file next to the Dockerfile has a service with both
  `build:` and a literal `image:` (no `${...}`), the plugin uses that image name and tag.
  Otherwise it uses the Dockerfile's folder name, for example `user-service` (tag `latest`).
- **Combines compose files.** Choose several files in one picker. They run as
  `docker compose -f a.yml -f b.yml <command>` from the first file's directory, so that
  directory's `.env` applies.
- **Runs images with their ports published.** *Run* publishes every port the image `EXPOSE`s on
  the same host port (`-p 8080:8080/tcp`) and runs in the foreground in the pane. Press Ctrl+C
  to stop it.
- **Uses your environment.** Commands run in your login, interactive shell (`$SHELL -lic`), so
  `DOCKER_HOST`, contexts and `PATH` set in your rc file apply.
- **Generic.** It doesn't pass build arguments or build your project first. If the Dockerfile
  copies `target/*.jar`, build the jar first, for example with the [Maven plugin](../maven/README.md).
- **Cleans up after itself.** A one-shot command (build, `up -d`, `down`, `restart`) closes its
  pane 5 seconds after it succeeds. A failed one waits for Return. Commands that run until you
  stop them, or that show output to read (*Run*, `up`, `logs -f`, `ps`), always wait for Return.
  The pane's last line is `[docker-exit=N]`.

## Requirements

- Rex 1.0 or newer.
- Docker with the Compose v2 plugin (`docker compose`), on your shell's `PATH`.

## Installation

Install the repository as described in the [main README](../../README.md#installation), then
add to `~/.config/rex/init.lua`:

```lua
require("docker").setup()
```

Reload with `rex config reload`.

## Usage

| Command palette entry | Commands |
|---|---|
| *Docker: Build / Run Image…* | Build image · Rebuild image (`--no-cache --pull`) · Run image · Build and run |
| *Docker: Compose…* | `up -d` · `up` · `down` · `restart` · `logs -f` · `ps` |
| *Docker: Show Containers* | A read-only view in a split on the right: every container grouped by compose project, *Testcontainers* and *Other*, with a coloured state (green running/healthy, yellow starting/restarting/paused, red unhealthy/failed exit/dead, dim stopped), ports, uptime and image. Refreshes every 3 seconds. The view takes focus, so press Return (or Ctrl+C) to close it. |
| *Docker: Containers (stop, remove, …)* | Every container on the machine, running first. Choose any number, or a whole group (a compose project, or *All Testcontainers*), then Stop · Stop and remove · Restart · Start · Follow logs |

Both pickers also accept typed text. In the image picker, typed text runs as
`docker <text>`, for example `image rm user-service`. In the compose picker, it runs as
`docker compose -f … <text>`, for example `pull` or `up -d --build`.

From a terminal or script:

```sh
rex do docker_image   dir="$PWD" command=build_run                 # build_run | build | rebuild | run
rex do docker_image   dir="$PWD" dockerfile=app/Dockerfile image=my-app:dev command=build
rex do docker_compose dir="$PWD" files="docker-compose-postgres.yml,docker-compose-kafka.yml" command="up -d"
rex do docker_ps                                                        # open the live view
rex do docker_containers containers="testcontainers" command=remove     # stop | remove | restart | start | logs
rex do docker_containers containers="project:docker,postgres,3cf376b22c87" command=stop
```

`dockerfile` and `files` take a path relative to `dir` or an absolute path. `files` is a
comma-separated list. `containers` takes names, ID prefixes, `project:<name>`, `testcontainers`
or `all`, separated by commas. *Stop and remove* runs `docker rm -f -v`, which also deletes the
containers' anonymous volumes.

## Configuration

Pass options to `setup`. Every option is optional.

```lua
require("docker").setup{
  compose_key   = "alt+cmd+d",     -- also bind a key (no keys are bound by default)
  compose_split = "below",
  run_args      = "--rm -it -e SPRING_PROFILES_ACTIVE=local",
  compose_commands = {
    { id = "up -d --build", title = "Rebuild and start" },
    { id = "logs -f", title = "Follow logs", keep = true },
  },
}
```

| Option | Default | Description |
|---|---|---|
| `image_action` / `compose_action` | `"docker_image"` / `"docker_compose"` | Action names, used by `rex.bind` and `rex do`. |
| `image_title` / `compose_title` | `"Docker: Build / Run Image…"` / `"Docker: Compose…"` | Names in the command palette. |
| `category` | `"Docker"` | Command palette category. |
| `image_key` / `compose_key` | `false` | Shortcut for each action. `false` binds nothing. |
| `containers_action` / `containers_title` / `containers_key` | `"docker_containers"` / `"Docker: Containers (stop, remove, …)"` / `false` | The containers action. |
| `ps_action` / `ps_title` / `ps_key` | `"docker_ps"` / `"Docker: Show Containers"` / `false` | The read-only view action. |
| `ps_split` | `"right"` | Where the view opens. |
| `ps_refresh` | `3` | Seconds between refreshes. `false` shows the list once and waits for Return. |
| `image_split` / `compose_split` / `containers_split` | `"below"` / `"right"` / `"right"` | Where the pane opens: `"below"` or `"right"`. |
| `container_commands` | five commands | Items in the containers picker: `{ id, title, icon, cmd, keep }`. In `cmd`, `{ids}` is replaced by the chosen container IDs and `{first}` by the first one. |
| `image_commands` | four commands | Items in the image picker: `{ id, title, icon, keep }`. The built-in ids are `build`, `rebuild`, `run` and `build_run`. Any other id runs as `docker <id>`. |
| `compose_commands` | six commands | Items in the compose picker. `id` is appended to `docker compose -f …`. |
| `run_args` | `"--rm -it"` | Extra `docker run` flags. Exposed ports are added automatically. |
| `shell` | `$SHELL` or `/bin/sh` | Shell that runs the command. |
| `shell_args` | `{ "-lic" }` | Flags before the script. |
| `close_after` | `5` | Seconds a one-shot command's pane stays after success. `0` closes at once, `false` never closes. |
| `wait_on_failure` | `true` | After a failed one-shot command, wait for Return before closing. |
| `label_suffix` | `"-docker"` | The pane is labelled `<folder><suffix>`. |

`keep = true` on a command makes its pane always wait for Return.

## Agents and scripts

```sh
id=$(rex do docker_compose dir="$PWD" files=docker-compose.yml command="up -d" --json | jq -r .block_id)
rex capture -b "$id" --trim | grep -oE 'docker-exit=[0-9]+'
```

`docker_image` returns `{ block_id, dockerfile, image, dir, command }`, and `docker_compose`
returns `{ block_id, files, dir, command }`. `docker_containers` returns
`{ block_id, containers, ids, command }`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `no Dockerfile in or below <dir>` | `cd` closer to the project, or pass `dir=`. |
| `lstat /target: no such file or directory` | The Dockerfile copies a build output. Build the project first. |
| `docker compose ps` lists more containers than the files define | Compose groups containers by project name, which defaults to the directory name. Files in the same directory share one project. |
| `port is already allocated` on *Run* | Another container or process uses an exposed port. Stop it, or set your own `-p` with a typed `run …` command. |
