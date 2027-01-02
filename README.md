# Java dev Rex plugins

Community plugins for Java developers using [Rex](https://www.superlogical.com/rex), the terminal
workspace by Superlogical. Each plugin is a small Lua module that adds actions, shortcuts and command palette
entries through Rex's [Lua configuration](https://www.superlogical.com/rex/docs/customize/config).

> Not affiliated with or endorsed by Superlogical.

## Plugins

| Plugin | What it does |
|---|---|
| [maven](plugins/maven/README.md) | Pick a Maven project near the focused pane and build it in a split, with the right `mvnw`, JDK and shell environment. Auto-closes on success. |
| [gradle](plugins/gradle/README.md) | Run a Gradle task for the project of the focused pane in a split, with the right `gradlew` and JDK. Auto-closes on success. |
| [docker](plugins/docker/README.md) | From the command palette: build, rebuild or run a Dockerfile, or run one or more compose files together (`up`, `down`, `logs`, …), near the focused pane. List every container on the machine and stop or remove the ones you choose. |
| [tabs](plugins/tabs/README.md) | *Go to Tab…*: a command palette picker of every tab in every session, by title, session or folder. |
| [tests](plugins/tests/README.md) | Pick a failed Maven or Gradle test and open its file at the failing line, in your editor in a split. Java and Kotlin. |

![Maven plugin: pick a project, pick a goal, the build runs in a split and the pane closes on success](images/maven-demo.gif)

![Docker plugin: pick Compose from the command palette, choose a command, and docker compose runs in a split](images/docker-demo.gif)

![Go to Tab: type part of a tab name and jump to it, across all sessions](images/tabs-demo.gif)

| Maven goal picker | Docker in the command palette | Go to Tab |
|---|---|---|
| <img src="images/maven.png" width="330" alt="Goal picker: full build and tests, build without tests, install, unit tests only"> | <img src="images/docker.png" width="330" alt="Command palette with the actions Compose, Show Containers, Build / Run Image and Containers"> | <img src="images/tabs.png" width="330" alt="Go to Tab picker listing tabs with their session, folder and number"> |

## Installation

### With Amber

If you use the [Amber](https://github.com/rawnly/amber) plugin manager, add one line to
`amber.setup` in your Rex configuration:

```lua
amber.setup({
  plugins = {
    { "dimasorik/java-dev-rex-plugins" },
  },
})
```

Then install:

```sh
rex config reload
amber install dimasorik/java-dev-rex-plugins
```

This enables all five plugins. Use `opts` to configure one, or turn it off with `false`:

```lua
{ "dimasorik/java-dev-rex-plugins", opts = { maven = { key = "cmd+shift+b" }, docker = false } }
```

### Without a plugin manager

Rex's configuration is a Lua file that can `require` other files. Clone this repository and add its
`plugins` directory to Lua's module path.

1. Clone the repository:

   ```sh
   git clone https://github.com/dimasorik/java-dev-rex-plugins.git \
     ~/.config/rex/plugins/java-dev-rex-plugins
   ```

2. Add to `~/.config/rex/init.lua` (create it if it doesn't exist), then enable the plugins you
   want:

   ```lua
   local PLUGINS = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config"))
     .. "/rex/plugins/java-dev-rex-plugins/plugins"
   package.path = PLUGINS .. "/?.lua;" .. PLUGINS .. "/?/init.lua;" .. package.path

   require("maven").setup()
   require("gradle").setup()
   require("docker").setup()
   require("tabs").setup()
   require("tests").setup()
   ```

3. Check and load the configuration:

   ```sh
   rex config check
   rex config reload
   ```

Rex doesn't watch the configuration for changes. Run `rex config reload` after every change.

### First steps

Focus a pane in a Maven project and press **Alt+Cmd+M** to build it (**Alt+Cmd+G** for Gradle), or open the command palette
(**Cmd+Shift+P**) and type *docker* or *tab*. The same actions work from a terminal:

```sh
rex do mvn_build dir="$PWD" goal="clean verify"
rex do gradle_run dir="$PWD" task="build"
rex do docker_compose dir="$PWD" files=docker-compose.yml command="up -d"
rex do docker_ps
```

Each plugin's README, linked in the table above, lists its usage, options and troubleshooting.

### Updating

With Amber: `amber update dimasorik/java-dev-rex-plugins`. Otherwise:

```sh
git -C ~/.config/rex/plugins/java-dev-rex-plugins pull
rex config reload
```

### Removing

With Amber, set the plugin to `false` in `opts`, or delete the spec and run `amber clean`. Otherwise,
delete the plugin's `require(...)` line from `init.lua`, run `rex config reload`, and delete the
clone when no plugin is left.

## Plugin conventions

Every plugin in this repository:

- lives in `plugins/<name>/`, with `init.lua` as its entry point and a `README.md`, and is listed in
  `lua/java-dev-rex-plugins/init.lua` for Amber users;
- is enabled with `require("<name>").setup(opts)`, and does nothing until `setup` is called;
- works with no options, and documents every option in its README;
- binds a shortcut only when that is the point of the plugin, and accepts `key = false` to skip it;
- uses only the [Rex Lua API](https://www.superlogical.com/rex/docs/reference/lua) and the Lua
  5.1 standard library (Rex disables `io.popen` and `os.execute`; use `rex.exec`);
- exposes its actions to `rex do` with arguments, so agents and scripts can use it without the UI.

## Developing

1. Point `package.path` in your `init.lua` at your clone (step 2 above).
2. Edit, then `rex config check && rex config reload`.
3. Run the action with `rex do <action> key=value ...`, or try a script without reloading:
   `rex do ./script.lua`.

`rex keymap` shows which file and line bound each shortcut, and `rex config check` reports load
errors with their location.

Run the tests with `lua test/run.lua` (Lua 5.4) from the repository root. They use a fake `rex`
global (`test/helper.lua`) and real temp folders, so they need no running Rex. CI runs them on every
pull request.

## Contributing

Issues and pull requests are welcome. For a new plugin, follow the conventions above and add a
row to the [plugins table](#plugins), with a `test/<plugin>_test.lua`. Changes go through pull
requests; `main` only accepts them once CI passes. Keep plugins dependency-free and portable across macOS and
Linux where Rex supports it.

## Related

- [pi-rex](https://github.com/dimasorik/pi-rex): pi extension that runs long commands in a Rex pane you can watch.
- [pi-mermaid](https://github.com/dimasorik/pi-mermaid): pi extension that draws Mermaid diagrams in the transcript.
- [cc-rex](https://github.com/dimasorik/cc-rex): runs Claude Code's long commands in a Rex pane you can watch.

## License

[MIT](LICENSE)
