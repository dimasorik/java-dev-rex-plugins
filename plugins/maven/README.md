# Maven plugin for Rex

Build Maven projects from [Rex](https://www.superlogical.com/rex) without leaving the pane you
are working in. Press **Alt+Cmd+M**, pick a project, pick a goal, and the build runs in a split
below the focused pane, with the JDK and Maven your project expects.

![Pick a project, pick a goal, the build runs in a split and the pane closes on success](../../images/maven-demo.gif)

## What it does

- **Finds projects near you.** It looks for `pom.xml` in the focused pane's directory and up to
  two levels below it. If there are none, it uses the project the directory sits inside
  (handy when the pane is in `src/main/java/...`). With one match it skips the picker.
- **Uses the right Maven.** It prefers `./mvnw` from the project or any parent directory up to
  the git repository root, so multi-module wrappers work and a stray `~/mvnw` is ignored.
  Without a wrapper it runs `mvn`, bypassing shell aliases such as oh-my-zsh's `mvn-or-mvnw`.
- **Uses the right JDK.** Version managers usually switch `JAVA_HOME` from a prompt hook, which
  never runs for a one-off command. The plugin asks your version manager directly, from the
  project directory, so `.tool-versions`, `.mise.toml`, `.sdkmanrc` or `.java-version` apply.
  See [JDK selection](#jdk-selection).
- **Uses your environment.** The build runs in your login, interactive shell (`$SHELL -lic`), so
  `PATH`, proxies and tokens set in `~/.zshrc` / `~/.bashrc` (for example a private repository
  token) are available to Maven.
- **Cleans up after itself.** The pane closes 5 seconds after a successful build. A failed build
  keeps the pane open until you press Return, so you can read the log.
- **Works for agents and scripts.** Everything can be passed as arguments to `rex do`, and the
  pane's last line is always `[mvn-exit=N]`. See [Agents and scripts](#agents-and-scripts).

## Requirements

- Rex 1.0 or newer.
- Maven: a project `mvnw`, or `mvn` on your shell's `PATH`.
- Optional: one of [mise](https://mise.jdx.dev), [asdf](https://asdf-vm.com),
  [SDKMAN!](https://sdkman.io) or [jenv](https://www.jenv.be) for per-project JDKs.

## Installation

Install the repository as described in the [main README](../../README.md#installation), then
add to `~/.config/rex/init.lua`:

```lua
require("maven").setup()
```

Reload with `rex config reload`. Check with `rex keymap | grep mvn_build`.

## Usage

| How | What happens |
|---|---|
| **Alt+Cmd+M** | Pick a project near the focused pane, then a goal. |
| Command palette (**Cmd+Shift+P**) → *Maven: Build Project…* | Same as the shortcut. |
| `rex do mvn_build` | Same, from a terminal. |
| `rex do mvn_build dir="$PWD" project=my-app goal="clean verify"` | No questions asked. |

The goal list includes **Run Spring Boot app** (`spring-boot:run`): the app runs in the split until
you press Ctrl+C there, then the pane waits for Return so you can read the log.

The goal picker offers `clean verify`, `clean verify -DskipTests`, `clean install -DskipTests`
and `test`. You can also type any goal and flags, for example `-pl my-module -am package`.

To close a pane that is still open: **Alt+Cmd+Down** to focus it, then **Cmd+W**, or press
Return after a failed build.

## Configuration

Pass options to `setup`. Every option is optional.

```lua
require("maven").setup{
  key          = "cmd+shift+b",   -- or false to bind no key
  jdk          = "sdkman",        -- see JDK selection
  close_after  = false,           -- keep every pane open
  goals        = {
    { id = "clean verify", title = "Full build + tests" },
    { id = "spotless:apply", title = "Format code" },
  },
}
```

| Option | Default | Description |
|---|---|---|
| `key` | `"alt+cmd+m"` | Shortcut for the action. `false` binds nothing. |
| `action` | `"mvn_build"` | Action name, used by `rex.bind` and `rex do`. |
| `title` | `"Maven: Build Project…"` | Name in the command palette. |
| `category` | `"Maven"` | Command palette category. |
| `goals` | four common goals | Items in the goal picker: `{ id = "<goal and flags>", title = "...", icon = "..." }`. |
| `jdk` | `"auto"` | How `JAVA_HOME` is chosen. See below. |
| `java_version` | `nil` | Version for the `java_home` strategy, e.g. `"21"`. |
| `shell` | `$SHELL` or `/bin/sh` | Shell that runs the build. |
| `shell_args` | `{ "-lic" }` | Flags before the script. `-l` and `-i` load your profile and rc file. Use `{ "-c" }` for a clean, fast shell. |
| `wrapper` | `true` | Prefer `mvnw` from the project or a parent directory. |
| `close_after` | `5` | Seconds the pane stays after a successful build. `0` closes at once, `false` never closes. |
| `wait_on_failure` | `true` | After a failed build, wait for Return before closing. |
| `label_suffix` | `"-mvn"` | The pane is labelled `<artifactId><suffix>`. |

## JDK selection

`jdk` takes one strategy name, a list tried in order, `"auto"`, or `false`. The first strategy
that returns an existing directory sets `JAVA_HOME`. If none does, the `JAVA_HOME` your shell
already has is left alone. The pane prints the `JAVA_HOME` it used on its first line.

| Strategy | Asks | Honours |
|---|---|---|
| `mise` | `mise where java` | `.mise.toml`, `.tool-versions`, global config |
| `asdf` | `asdf where java` | `.tool-versions` in the project or a parent, then `~/.tool-versions` |
| `sdkman` | `sdk env` (when `.sdkmanrc` exists), then `$JAVA_HOME` or `candidates/java/current` | `.sdkmanrc`, SDKMAN default |
| `jenv` | `jenv javahome` | `.java-version`, jenv global |
| `java_home` | `/usr/libexec/java_home [-v <java_version>]` | macOS only; the newest JDK or the requested version |
| `"auto"` | `mise`, `asdf`, `sdkman`, `jenv` in that order | |
| `false` | nothing | your shell's `JAVA_HOME`, or Maven's own detection |

Examples:

```lua
require("maven").setup{ jdk = "asdf" }                                   -- asdf only
require("maven").setup{ jdk = { "sdkman", "java_home" }, java_version = "21" }  -- SDKMAN, else JDK 21
require("maven").setup{ jdk = false }                                    -- don't touch JAVA_HOME
```

## Agents and scripts

Coding agents running in Rex (Claude Code, Codex, Pi, ...) can run builds where you can watch
them, and read only the result:

```sh
id=$(rex do mvn_build dir="$PWD" goal="clean verify" --json | jq -r .block_id)
# poll until the pane prints its exit code
rex capture -b "$id" --trim | grep -oE 'mvn-exit=[0-9]+'
# on failure, read only the errors
rex capture -b "$id" --trim | grep -E 'ERROR|FAIL' | tail -n 50
```

`rex do mvn_build` returns `{ block_id, project, dir, command }`. Poll the pane for
`[mvn-exit=N]` rather than the process exit status: after a successful build the pane closes
itself, and then there is no process left to ask.

A snippet for an agent instructions file (`AGENTS.md`, `CLAUDE.md`):

```markdown
When `$REX_BLOCK` is set you are running inside Rex. Run Maven builds with
`rex do mvn_build dir="$PWD" goal="<goal>" --json` instead of running mvn directly,
poll `rex capture -b <block_id> --trim | grep -oE 'mvn-exit=[0-9]+'` every few seconds,
and on failure read only `grep -E 'ERROR|FAIL'` from the capture.
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `mvn: command not found` | Maven isn't on the `PATH` your rc file sets. Check `$SHELL -lic 'command -v mvn'`. |
| Wrong Java version | Look at the `JAVA_HOME=` line at the top of the pane. Set `jdk` explicitly, or check your version file with `asdf current java` / `mise current java`. |
| `release version 21 not supported` | Same as above: the JDK is older than the project's `maven.compiler.release`. |
| Shell startup messages before the build | Expected with `-i`. Use `shell_args = { "-lc" }` or `{ "-c" }` if your environment doesn't need the rc file. |
| The pane closes before I can read it | Raise `close_after`, or set it to `false`. |
| `no pom.xml in or below <dir>` | The focused pane's directory has no project within two levels. `cd` closer, or pass `dir=`. |
