# Gradle plugin for Rex

Run Gradle tasks from [Rex](https://www.superlogical.com/rex) without leaving the pane you are
working in. Press **Alt+Cmd+G**, pick a task, and it runs in a split below the focused pane, with
the JDK your project expects.

## What it does

- **Finds the project.** It uses the focused pane's directory or the nearest parent with a
  `build.gradle(.kts)` or `settings.gradle(.kts)`, up to the git repository root. In a
  subproject, Gradle runs that subproject's tasks. If there is none above, it lists the projects
  up to two levels below and lets you pick.
- **Uses the right Gradle.** It prefers `./gradlew` from the project or any parent up to the git
  root; without one it runs `gradle` from your `PATH`.
- **Uses the right JDK and your environment**, the same way as the [Maven plugin](../maven/README.md#jdk-selection):
  your version manager is asked from the project directory, in your login, interactive shell.
- **Cleans up after itself.** The pane closes 5 seconds after success; a failure keeps it open
  until you press Return. The last line is always `[gradle-exit=N]`.

Needs the Maven plugin's files (`plugins/maven/`), which come with this repository; the Maven
plugin itself doesn't have to be enabled.

## Installation

Install the repository as described in the [main README](../../README.md#installation), then
add to `~/.config/rex/init.lua`:

```lua
require("gradle").setup()
```

Reload with `rex config reload`. Check with `rex keymap | grep gradle_run`.

## Usage

| How | What happens |
|---|---|
| **Alt+Cmd+G** | Pick a task for the focused pane's project. Type any task, e.g. `bootRun` or `:api:test`. |
| Command palette, *Gradle: Run Task…* | The same. |
| `rex do gradle_run dir="$PWD" task="build"` | No pickers: for scripts and agents. Returns the new pane's `block_id`. |

The task list includes **Run Spring Boot app** (`bootRun`): the app runs in the split until you
press Ctrl+C there, then the pane waits for Return so you can read the log.

## Configuration

```lua
require("gradle").setup{
  key          = "alt+cmd+g",   -- false: no key
  tasks        = { { id = "build", title = "Build + tests" }, { id = "bootRun", title = "Run app" } },
  jdk          = "auto",        -- "mise" | "asdf" | "sdkman" | "jenv" | "java_home" | list | false
  java_version = nil,           -- for jdk = "java_home", e.g. "21"
  wrapper      = true,          -- false: always use gradle from PATH
  close_after  = 5,             -- seconds after success; false keeps the pane open
  wait_on_failure = true,
}
```
