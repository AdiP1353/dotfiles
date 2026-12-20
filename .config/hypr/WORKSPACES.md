# Workspace shortcuts

A **workspace** is a separate screen of windows. Workspaces 1, 2 and 3 always
exist. Any other workspace is created when you go to it or move a window to it,
and disappears once it is empty.

`Super` is the Windows key. Number shortcuts cover workspaces 1 to 9.
`Super` + `H` shows every shortcut in a searchable window.

## The number keys

One rule for every number key:

| Shortcut | What it does |
|---|---|
| `Super` + `1`–`9` | Go to that workspace |
| `Super` + `Shift` + `1`–`9` | Move the window to that workspace and go with it |
| `Super` + `Ctrl` + `1`–`9` | Move the window to that workspace and stay where you are |

### Workspaces with their own app

Workspaces 1 to 6 each have an app. Opening an app any other way (launcher,
terminal, a link) puts it on the workspace you are on.

| Workspace | App |
|---|---|
| 1 | Firefox |
| 2 | Spotify |
| 3 | Claude |
| 4 | Obsidian |
| 5 | Zed |
| 6 | Discord |

`Super` + number always takes you to that workspace. It also does one of these:

- If the app is not running, it starts the app there.
- If the app is hidden in the background or the scratchpad, it brings the app
  back onto that workspace.
- If you moved the app to another workspace, it leaves the app there. Use
  `Alt` + `Tab` or the overview to get to the app.

To change the app for a workspace, edit `workspaceApps` at the top of
`config/binds.lua`.

## Moving a window while you drag it

`Super` + `Shift` + `1`–`9` also works while you are holding or dragging a
window (by its title bar, with `Super` + left drag, or anywhere on it). The
window moves to that workspace and you go with it. During a `Super` + left
drag, `Super` is already held, so press `Shift` + the number.

## The overview

The overview shows all your workspaces side by side, with each window where
it is. An empty **new** workspace (`+`) is at the end.

Open the overview with `Super` + `Tab`, or swipe up with four fingers on the
touchpad.

| In the overview | What it does |
|---|---|
| Drag a window onto a workspace | Move the window there. The overview stays open, so you can move more windows |
| Drag a window onto `+` | Move the window to a new workspace |
| Click a window | Go to that window |
| Click a workspace | Go to that workspace |
| Middle-click a window | Close that window |
| Arrow keys, then `Enter` | Choose a workspace and go to it |
| `1`–`9` | Go to that workspace |
| `Esc`, `Super` + `Tab`, or click the background | Close the overview |

A **new** workspace gets the lowest number that is not in use. For example,
if workspaces 1 to 5 exist, the new one is 6. This is the same for `+` in the
overview, "new" in the window menu, and the `Super` + `Ctrl` + `↓` shortcuts.

The overview shows the workspaces on the screen you are using. The pictures
of the windows are taken when the overview opens. They update after you move
or close a window.

## Other ways to go to a workspace

| Shortcut | What it does |
|---|---|
| `Super` + `Ctrl` + `→` | Next workspace |
| `Super` + `Ctrl` + `←` | Previous workspace |
| `Super` + `Ctrl` + `↑` | Back to the workspace you were just on (press again to return) |
| `Super` + `Ctrl` + `↓` | Open a new workspace |
| `Super` + mouse wheel | Scroll down for the next workspace, up for the previous one |
| Four-finger swipe left or right | Previous or next workspace |
| Click a number in the top bar | Go to that workspace |

## Other ways to move a window

These act on the window you are using (the focused window).

| Shortcut | What it does |
|---|---|
| `Super` + `Ctrl` + `Shift` + `→` | Move the window to the next workspace and go with it |
| `Super` + `Ctrl` + `Shift` + `←` | Move the window to the previous workspace and go with it |
| `Super` + `Ctrl` + `Shift` + `↓` | Move the window to a new workspace and go with it |
| `Super` + `Shift` + mouse wheel | Move the window to the next workspace (scroll down) or the previous one (scroll up), and go with it |
| `Super` + `M` | Open the window menu. On its "move to" line, choose a workspace with `←` and `→`, then press `Enter`. The window moves and you stay where you are |
| `Alt` + right-click a window | Open the window menu for that window, at the cursor |

## Setups: open a set of apps on their workspaces

A setup opens several apps, each on its own workspace, in one step. Press
`Super` + `Space`, type `/` and the name of the setup (for example `/study`),
then press `Enter`.

- An app that is not open starts on its workspace.
- An app that is already open moves to its workspace. A second copy of it does
  not open.
- When all the apps are in place, you go to the setup's `go` workspace.

The setups are in `~/.config/rice/setups.conf`. To edit them, type `/edit` in
the launcher. Changes apply as soon as you save the file.

To see what a setup will do without running it:

```bash
qs -c rice ipc call setups check study
```

## Hidden workspaces

A hidden workspace sits on top of your normal workspaces. It opens over
whatever you are doing and closes again with the same shortcut. There are two:

- **Scratchpad**: for windows you want to keep nearby but out of the way, such
  as a terminal or notes.
- **Background**: where apps go when you "close" them but they keep running.
  Today that is Spotify (see below).

| Shortcut | What it does |
|---|---|
| `Super` + `S` | Open or close the scratchpad |
| `Super` + `Shift` + `S` | Send the window to the scratchpad. If the window is already in a hidden workspace, bring it back to your current workspace |
| `Super` + `B` | Open or close the background workspace |

Hidden workspaces have no "delete" step. One that is empty disappears on its
own. The overview does not show hidden workspaces.

### Apps that keep running when closed

`Super` + `Q` closes a window. For Spotify it hides the window in the background
workspace instead, so the music keeps playing. To get Spotify back, press
`Super` + `2`, or open the background workspace with `Super` + `B`.

Quitting from inside Spotify (`Ctrl` + `Q` or its menu) still quits it fully.

To add another app, put its window class in `hideOnClose` at the top of
`config/binds.lua`. To find an app's class, run `hyprctl activewindow` while
the app is focused and read the `class:` line.

## Moving windows within a workspace

| Shortcut | What it does |
|---|---|
| `Super` + arrow keys | Move focus to the window in that direction |
| `Super` + `Shift` + arrow keys | Move the window in that direction |
| `Super` + left mouse drag | Move a window |
| `Super` + right mouse drag | Resize a window |
| `Super` + `Alt` + `Space` | Switch the window between tiled and floating |
| `Super` + `J` | Switch the split direction |

## Where this lives

- Shortcuts and the app for each workspace: `~/.config/hypr/config/binds.lua`
- Four-finger swipes: `~/.config/hypr/config/inputs.lua`
- Workspaces 1–3 that always exist: `~/.config/hypr/config/workspaces.lua`
- Overview: `~/.config/quickshell/rice/Overview.qml`
- Setups: `~/.config/rice/setups.conf` (the list) and
  `~/.config/quickshell/rice/Setups.qml` (how they run)
- Apply changes to the Hyprland files: `hyprctl reload`. The rice shell
  (overview, setups, help window) reloads on its own when you save its files.
- Check the Hyprland files for mistakes: `hyprctl configerrors` (no output means no errors)

## Old shortcuts that were replaced

### 23 Nov 2026

| Old shortcut | Now |
|---|---|
| `Super` + `1`–`5` (open an app wherever it was) | `Super` + `1`–`9` goes to the workspace and starts its app if needed |
| `Super` + `Ctrl` + `1`–`9` (go to a workspace) | `Super` + `1`–`9` |
| `Super` + `Shift` + `Alt` + `1`–`9` (move the window, stay) | `Super` + `Ctrl` + `1`–`9` |
| `Super` + mouse wheel down went to the previous workspace | It now goes to the next one, the same as every other wheel shortcut |
| `Super` + `Ctrl` + mouse wheel (a copy of `Super` + mouse wheel) | Removed. Use `Super` + mouse wheel |
| `Super` + `Ctrl` + `Shift` + mouse wheel (move the window) | `Super` + `Shift` + mouse wheel |
| The top bar listed workspaces in the order they were made (1 2 3 5 4) | It lists them by number |
| `Super` + `Shift` + mouse wheel (move the window to another monitor) | Removed. There is only one screen. It now moves the window between workspaces |
| Drag a window onto a circle in the top bar | Removed: it looked for Noctalia's circles, and the rice bar replaced that bar. Use the overview (`Super` + `Tab`), or `Super` + `Shift` + number while you drag the window |
| New workspace (`+`, "new", `Super` + `Ctrl` + `↓`) could be workspace 1, 2 or 3 when one of them was empty | A new workspace is the lowest number not in use |

### 13 Nov 2026

| Old shortcut | Now |
|---|---|
| `Super` + `Ctrl` + `Shift` + `S` (send to scratchpad) | `Super` + `Shift` + `S` |
| `Super` + `Shift` + `Ctrl` + `1`–`3` (move window) | `Super` + `Shift` + `1`–`9` |
| `Super` + `Alt` + `1`–`3` (go to workspace) | `Super` + `1`–`9` |
| `Super` + `1`–`3` and `Super` + `Shift` + `1`–`3` (focus or move to monitor) | Removed. No monitors were set up for them, so they did nothing |

The `binds.lua.bak-2026-11-13` backup in `~/.config/hypr/config/` holds the
shortcuts from before 13 Nov.
