# Tabs plugin for Rex

Jump to any tab in any [Rex](https://www.superlogical.com/rex) session from the keyboard. Rex's
own *Change Session…* picks a session, and Option+Cmd+] / [ step through tabs one at a time. This
plugin lists every tab at once, so you can type part of its name and go straight there.

![Type part of a tab name and jump to it, across all sessions](../../images/tabs-demo.gif)

## What it does

- **Lists every tab** in every session on this Rex server, and on other servers Rex knows about
  (`rex.servers()`).
- **Shows what each tab is**: the tab's name if you renamed it, otherwise the title of its
  focused pane (for example `π - my-app`). Below it are the session name, the pane's folder, and
  for a renamed tab the pane's title (`work · ~/src/my-app`). You can filter on any of them.
- **Marks where you are.** The current tab shows *current*, the others their tab number.
- **Switches** to the chosen tab with Rex's own `session.select`.

## Requirements

- Rex 1.0 or newer.

## Installation

Install the repository as described in the [main README](../../README.md#installation), then
add to `~/.config/rex/init.lua`:

```lua
require("tabs").setup()
```

Reload with `rex config reload`.

## Usage

| How | What happens |
|---|---|
| Command palette (**Cmd+Shift+P**) → *Go to Tab…* | Pick a tab and show it. |
| `rex do goto_tab tab=my-app` | Show the first tab whose title contains `my-app`. |

`rex do goto_tab` needs **Remote Control** turned on in Rex's Settings under General, because
switching tabs is a client action. The command palette doesn't need it.

## Configuration

```lua
require("tabs").setup{ key = "cmd+shift+t" }
```

| Option | Default | Description |
|---|---|---|
| `key` | `false` | Shortcut for the picker. `false` binds nothing. |
| `action` | `"goto_tab"` | Action name, used by `rex.bind` and `rex do`. |
| `title` | `"Go to Tab…"` | Name in the command palette. |
| `category` | `"Tabs"` | Command palette category. |
| `servers` | `true` | Also list tabs from other Rex servers. |
