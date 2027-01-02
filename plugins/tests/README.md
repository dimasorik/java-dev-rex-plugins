# Tests plugin for Rex

Jump from a failed test to the line that failed. After a Maven or Gradle test run, press
**Alt+Cmd+F**, pick a failure, and the test file opens at the failing line in your editor, in a
split next to the focused pane. Works for Java and Kotlin alike.

## What it does

- **Reads the test reports**, not the terminal: the JUnit XML files that Maven
  (`target/surefire-reports/`, `target/failsafe-reports/`) and Gradle (`build/test-results/`) write
  for every test class. So it works however the tests ran: with the [Maven](../maven/README.md) or
  [Gradle](../gradle/README.md) plugin, in your own terminal, or from your IDE.
- **Searches the whole project.** It starts at the git repository root of the focused pane (outside
  git, the outermost folder with a `pom.xml` or Gradle build file), so every module's reports are
  listed.
- **Finds the failing line.** From the stack trace it takes the innermost frame in the test class,
  including its inner classes and Kotlin lambdas: the assertion, not JUnit's or your code's frames.
- **Finds the file** by package path in the test's module, else by file name (Kotlin files don't have
  to sit in their package's folder).
- **Opens your editor** in a split that closes when you quit the editor. With one failure it opens
  at once; with more it shows a list: test, message, file and line.

Needs the Maven plugin's files (`plugins/maven/`), which come with this repository; the Maven
plugin itself doesn't have to be enabled.

Reports are kept until the next build, so a test class that failed earlier and wasn't run again is
still listed. `mvn clean` or `gradle clean` clears them.

## Installation

Install the repository as described in the [main README](../../README.md#installation), then
add to `~/.config/rex/init.lua`:

```lua
require("tests").setup()
```

Reload with `rex config reload`. Check with `rex keymap | grep test_failures`.

## Usage

| How | What happens |
|---|---|
| **Alt+Cmd+F** | Pick a failed test of the focused pane's project and open it at the failing line. |
| Command palette, *Tests: Go to Failed Test…* | The same. |
| `rex do test_failures dir="$PWD" test="OrderTest"` | No picker: opens the first failure whose `Class › test` contains `test`. Returns the new pane's `block_id`, the file and the line. |

## Editor

By default it runs `$VISUAL`, else `$EDITOR`, else `nano`, as `editor +LINE FILE`, in your login
shell. That form works in micro, nano, vim, Neovim, Emacs and Kakoune. Only a terminal editor can
run inside a Rex pane. [micro](https://micro-editor.github.io) is a good choice if you don't use vim:
it has the usual Ctrl+S / Ctrl+Q / Ctrl+C / Ctrl+V keys, the mouse and syntax highlighting.

```sh
brew install micro
echo 'export EDITOR=micro' >> ~/.zshrc
```

Any other editor: give its command, with `{file}` and `{line}`. A desktop editor opens its own
window, so start it in the background with `editor_pane = false`:

```lua
require("tests").setup{ editor = { "hx", "{file}:{line}" } }                                -- Helix, in a split
require("tests").setup{ editor = { "subl", "{file}:{line}" }, editor_pane = false }           -- Sublime Text
require("tests").setup{ editor = { "idea", "--line", "{line}", "{file}" }, editor_pane = false } -- IntelliJ IDEA
require("tests").setup{ editor = { "code", "-g", "{file}:{line}" }, editor_pane = false }     -- VS Code
```

## Configuration

```lua
require("tests").setup{
  key         = "alt+cmd+f",   -- false: no key
  editor      = nil,           -- command with {file} and {line}; nil: $VISUAL / $EDITOR +LINE FILE
  editor_pane = true,          -- false: start the editor in the background (desktop editors)
  shell_args  = { "-lic" },    -- the editor runs in your login, interactive shell
}
```
