# Coal

A keyboard-first workspace for macOS. Keep your AI sessions on the left and switch the right side between code, a daily journal, a shell, and the web.

[![Coal running an orbit simulation in Vim, checking the results in a shell, opening an interactive plot in Web and recording a daily note](docs/coal.gif)](docs/coal.mp4)

[Watch the 20-second MP4](docs/coal.mp4?raw=true) · [Configuration](Resources/config.json) · [Build and test](docs/development.md)

The demo uses real Coal panes, a fictional project and scripted AI replies. It runs offline.

## Start

Use macOS 14 or later with Swift 6.1 or later and Apple Command Line Tools. From the repository root, run the following commands. The first build needs a network connection to download dependencies.

```sh
scripts/build
open dist/Coal.app
```

The build resolves pinned Swift packages, creates a locally signed app and checks it with a temporary profile. Move the app to Applications if you like. Coal doesn't require Ghostty, Accessibility access or Screen Recording.

**Already use a coding assistant?** The starter configuration launches `codex` in your home directory and opens a clean Vim buffer alongside it. Other sessions start on demand. If Codex isn't installed, press **⌘,** to choose a different executable. You can try the entire layout with `["/bin/zsh", "-l"]` in each session. Coal includes no model access or subscriptions.

## One window, two independent panes

| Keys | Result |
| --- | --- |
| ⌘1 … ⌘9 | Focus an AI session by position. Keep the right pane in place. |
| ⌥E · ⌥J · ⌥T · ⌥W | Open Code, Journal, Shell or split Web. |
| ⌥Space | Toggle Web and the previous tool. Web remembers its expanded width. |
| ⌥Tab | Move focus across the split. |
| ⌘Return | Expand the focused pane or restore the split. |
| ⇧⌘J · ⇧⌘K | Scroll a terminal up or down. |
| ⌘R | Reopen an exited terminal or reload the current web page. |
| ⌘, | Edit the configuration. Save and relaunch to apply changes. |

The thin rim marks the active pane. Switching leaves jobs, buffers and pages alive. The red window button hides Coal. Quitting ends sessions, so save work first. Your AI CLI controls conversation history and resumption.

## Make it yours

Edit `~/.config/coal-desktop/config.json`. Keep the other keys in the [starter file](Resources/config.json). For example, replace the `sessions` array with these three entries and change the commands to match the tools you have installed.

```json
[
  { "name": "Plan",   "command": ["claude"] },
  { "name": "Build",  "command": ["codex", "--model", "YOUR_MODEL"] },
  { "name": "Review", "command": ["codex", "resume", "YOUR_SESSION_ID"] }
]
```

- Pick **one to nine** unique labels. Set `project` to an existing absolute directory or a path starting with `~/`. An optional `directory` on a session overrides it.
- Commands are argument arrays. Each item is one argument, including paths with spaces. There is no shell interpolation. Use an absolute executable path if Finder doesn't inherit your shell's PATH.
- Set `editor` to `["nvim"]` or `["hx"]` to use your own editor setup. Set `shell` to `["fish", "-l"]` to change shells. `{shell}` expands to the login shell and `{resources}` points inside the app.
- To bring your own journal editor, use `["nvim", "{today}"]`. That placeholder resolves on process launch. The bundled Vim profile also handles midnight while running.
- Set `font` to a PostScript font name. JetBrains Mono falls back to the system monospace. `fontSize` accepts 10–26 points. `split` sets the left fraction from 0.30 to 0.70.
- Shortcuts are local by default. `globalShortcuts: true` reserves the numbered sessions and Option tool shortcuts across apps, including browsers. A registration conflict rolls back the entire set. This option uses US physical key positions.

### Code

In the bundled Vim profile, press Esc first, then Space followed by the letter. **Space E** opens the file tree. **Space W** saves. **Space R** saves and runs a named Python file using a nearby `.venv/bin/python` or `python3`. **Space T** hides or restores output without killing the process. Use **Ctrl-W Space** while the terminal is reading input.

### Journal

**⌥J** opens a local Markdown file for the day. Use **Space P** to toggle a quieter reading view and **:w** to save. TeX expressions keep their source notation. **:Journal 2030-06-10** opens another day. **:Journal** returns to today. Unsaved edits stay on their original date through midnight.

### Web

**⌘T** opens the tab picker. Type to search or enter an address. Use **J/K** to move up/down on an empty query, **Ctrl-J/K** when filtering, **/** to start a literal query, and **Delete** to close a selected tab on an empty query. **⌘L** selects the current address for replacement. **⌘D** toggles a saved suggestion. **⌘J** labels visible links, with Shift on the final letter to queue a background tab.

Use **⌘[ / ⌘]** for history, **Ctrl-Tab** to cycle tabs, **⌘W** to close, and **⇧⌘T** to reopen. YouTube uses **S/D** for slower/faster and **R** to reset. Local WebKit filtering is enabled by default. Set `filterAds` to false if a site breaks. Some ads can still play.

## Boundaries

Coal is a local, unsandboxed terminal host. Commands run with your user permissions. Only use trusted commands and projects. Each AI provider handles its own authentication and network traffic. Web uses a separate WebKit profile. Search queries go to DuckDuckGo. Full tab URL restoration is opt-in. Read [security and storage](SECURITY.md) before sharing a profile.

[MIT](LICENSE) · Terminal emulation by [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) · [Third-party notice](Resources/SwiftTerm-LICENSE.txt)
