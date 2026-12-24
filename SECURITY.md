# Security and local data

## Trust boundaries

Coal starts local processes with the privileges and environment of the user who launched it. AI clients, shell startup files and editor plugins can read files, run commands and use the network. Review the project and any command before launching. Use each CLI's own approval controls. A terminal pane provides no filesystem isolation.

Coal reads one fixed configuration in the user's home directory. It never imports a configuration from a project. Commands use executable paths and argument arrays. Do not put credentials in command arguments, config files or the repository. Use your tool's credential manager. Terminal clipboard escape requests are denied. User-initiated copy and paste stay available.

WebKit pages have no native command bridge. Page navigation is limited to web addresses, blank documents and embedded page resources. Terminal links open in Web. This is a compact browser with a local rule set. Extensions, complex pop-up sign-ins, downloads, permissions and protected streams may require a full browser.

## Storage

The app creates `~/.config/coal-desktop/` with owner-only directory permissions. Treat **the entire directory as sensitive**.

| Path | Contents |
| --- | --- |
| `config.json` | Local commands, paths and preferences |
| `journal/YYYY-MM-DD.md` | Daily entries in plain text |
| `vim/` | Swap files and persistent undo, which may retain deleted text |
| `web.json` | Saved links and, with `restoreTabs`, full URLs including queries and fragments |

WebKit independently persists cookies, caches and site storage for the app. Disabling tab restoration does not clear these. The CLI tools may also maintain their own history. Coal adds no analytics or transcript service.

Back up work before deleting local files. Closing a window keeps sessions alive. Quit the app before moving its state. To reset configuration, rename only `config.json` and relaunch. The other state remains in place.

## Reporting

Use GitHub private vulnerability reporting if enabled, or contact a maintainer privately. Reproduce with a fictional project. Exclude raw terminal logs, account IDs, tokens, journal files, URLs with secrets and desktop captures.
