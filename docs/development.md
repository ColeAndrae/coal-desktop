# Working on Coal

## Architecture

- `Sources/Core/Workspace.swift` owns split geometry preferences, session selection, keyboard focus and previous-tool history. Each action produces one or two visible pane identities.
- `Sources/Coal/Desk.swift` attaches live AppKit views to those identities. A single window controls keyboard routing before WebKit or SwiftTerm consumes a shortcut. The terminal host caches one PTY per visited session or tool. An exited process restarts only on request.
- `Sources/Coal/Browser.swift` owns the WebKit views, tab picker, shortcuts, opt-in restoration and local bookmarks. Restored tabs load on selection. The web view and terminal do not exchange page content.
- `Resources/` contains the default settings and the two Vim profiles. The release build copies an explicit file list. Local user settings stay outside this tree.

## Checks

Run these commands from a clean checkout on a Mac with a graphical login. No recording, Accessibility or API keys are needed.

```sh
scripts/check --core
scripts/check
scripts/privacy --history
scripts/build
```

The core suite checks 90,000 seeded transitions plus configuration, dates, path lookup, address policies and serialization. The distribution scanner looks for common sensitive data and unexpected files in the working tree and Git index. Before publishing, use the history option to check every reachable commit too. Review the staged diff and media manually as well.

The integration suite builds a separate executable with `SHOWCASE`. It runs disposable Vim and Bash processes, injects events directly into its own offscreen window and uses an ephemeral WebKit store. It checks focus, terminal reuse, Python output, journal saves, tab deletion, local filtering compilation and link hints. The timing is elapsed time for 240 warm dispatches. It excludes cold starts, screen compositing, model inference and network latency.

With Codex, Claude Code and Neovim installed, `scripts/check --providers` also executes the two CLI version commands and opens a fixture in Neovim. It never submits a model prompt.

The release build verifies the ad hoc signature and runs the signed executable with `--verify` against a fresh temporary profile before replacing the previous local build. Run the same check with `dist/Coal.app/Contents/MacOS/Coal --verify`. The app is built for the local architecture. Public binary distribution needs your own Developer ID signing and notarization.

The optional GitHub Actions workflow runs manually to avoid automatic macOS runner charges. Check your plan before enabling it. Test global shortcut collisions, keyboard layouts, your CLI authentication flow and popular sites interactively before a broader release.

## Recreate the demo

Install FFmpeg with libx264. From this directory's parent, run

```sh
scripts/check --record
scripts/render
```

The first command records only the fixture's AppKit surfaces and WebKit snapshots into `.build/frames`. The AI panes run the fixed text in `Demo/dialogue.sh`. The editor and shell execute `Demo/orbit.py`. The offline browser page plots the same integration equations independently in JavaScript. The journal uses a fictional date.

The renderer adds captions and a playback timeline, condenses waits and writes a silent H.264 movie and a looping GIF. It uses no screen capture API. Review every scene before committing. The app excludes the recording code and fixture files from release builds.
