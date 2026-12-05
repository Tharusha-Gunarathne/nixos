# Umbriel keybind guide

`Mod` is the Super (Windows) key. Press `q` to close this guide.
Press `Mod+Alt+/` for Umbriel's raw list of every active bind.

## Three rules that cover most keys

1. **Press it again to undo it.** Stack/unstack, scratchpad, fullscreen,
   maximize, floating, tabs, overview and every Noctalia panel are toggles.
2. **Add `Shift` to move instead of focus.** `Mod+Left` focuses left,
   `Mod+Shift+Left` moves the column left. Same for `Z`/`X` and `1`-`9`.
3. **`Z`/`X` mirror Left/Right**, so your left hand can do everything.

---

## Launching things

| Keys | Does | Use it when |
| --- | --- | --- |
| `Mod` `Mod` (double-tap) | Vicinae launcher | Opening any app, calculator, search |
| `Mod+B` | Noctalia launcher | You want Noctalia's launcher instead |
| `Mod+D` then `e` | Luciole file manager | Browsing files |
| `Mod+D` then `v` / `b` / `f` / `l` | VS Code / Edge / Ferdium / Lotion | Opening your daily apps in two keystrokes |
| `Mod+Return` | Kitty terminal | Quick terminal |
| `Mod+Shift+A` | Clipboard history (Vicinae) | Pasting something you copied earlier |

## Moving around

| Keys | Does | Use it when |
| --- | --- | --- |
| `Mod+Left/Right` or `Mod+Z/X` | Focus column left / right | Switching between side-by-side apps |
| `Mod+Up/Down` | Focus window up / down | Two windows stacked in one column |
| `Mod+H/J/K/L` | Same as arrows (vim style) | Your hands are on home row |
| `Mod+WheelUp/Down` | Focus left / right | Mouse in hand |
| `Mod+1`..`9` | Go to workspace | Separate tasks: 1 code, 2 browser, 3 chat |
| `Mod+O` | Overview of all workspaces | Lost a window, want the big picture |
| `Mod+F1` | Focus next window | Cycling without thinking about direction |

## Arranging columns

| Keys | Does | Use it when |
| --- | --- | --- |
| `Mod+Shift+Left/Right` or `Mod+Shift+Z/X` | Move column left / right | Reordering your strip |
| `Mod+Shift+Up/Down` | Move window up / down in its column | Reordering a stack |
| `Mod+Shift+1`..`9` | Send window to workspace | Moving a browser to workspace 2 |
| `Mod+C` | Center the focused column | Reading one window in the middle |
| `Mod+Shift+C` | Center a floating window | A floating window drifted to a corner |

## Stacking two windows in one column

| Keys | Does |
| --- | --- |
| `Mod+,` or `Mod+[` | Stack into the left column / **again** = back to its own full column |
| `Mod+.` or `Mod+]` | Same, towards the right |
| `Mod+W` | Turn the column into tabs / again = back to a stack |
| `Mod+Alt+Left/Right` or `Mod+Alt+Z/X` | Previous / next tab |

> **Scenario:** terminal running a dev server + a browser. Focus the
> terminal, press `Mod+.` and it stacks under the browser's column.
> Done debugging? `Mod+.` again and it gets its own column back.
> Want them as tabs instead? `Mod+W`.

## Sizing

| Keys | Does | Use it when |
| --- | --- | --- |
| `Mod+R` | Cycle width 1/3 → 1/2 → 2/3 → full | Fast resize, the one you'll use most |
| `Mod+Shift+R` | Cycle the other way | Overshot with `Mod+R` |
| `Mod+Minus` / `Mod+Equal` | Narrower / wider in small steps | Fine-tuning |
| `Mod+Ctrl+Minus` / `Mod+Ctrl+Equal` | Shorter / taller (in a stack) | Giving the top window more room |
| `Mod+Ctrl+F` | Full width (toggle) | Focus on one app, keep the bar and gaps |
| `Mod+M` | Maximize to screen edges (toggle) | Watching a video, no gaps |
| `Mod+F` | Fullscreen (toggle) | Games, presentations |

> **Scenario:** coding next to docs. `Mod+R` until the editor is 2/3,
> focus the docs with `Mod+X`, `Mod+R` until 1/3. They fill the screen.

## Floating, pinning, scratchpad

| Keys | Does | Use it when |
| --- | --- | --- |
| `Mod+T` | Float / tile (toggle) | A small dialog that shouldn't take a column |
| `Mod+Shift+T` | Jump between floating and tiled | Reaching a floating window behind tiles |
| `Mod+Shift+P` | Pin above everything (toggle) | Keep a video or calculator on top |
| `Mod+Shift+Space` | Send window to scratchpad / again = bring it back | Parking a music player or terminal |
| `Mod+Space` | Show / hide the scratchpad | Peek at the parked window from any workspace |
| `Mod+Tab` | Next window in the scratchpad | You parked more than one |

> **Scenario:** Spotify. Focus it, `Mod+Shift+Space`. It vanishes.
> From any workspace, `Mod+Space` shows it, `Mod+Space` hides it.

## Noctalia shell

| Keys | Opens |
| --- | --- |
| `Mod+S` | Control center |
| `Mod+A` | Calendar |
| `Mod+P` | Power menu (lock, logout, reboot, shutdown) |
| `Mod+Shift+Tab` | Wallpaper picker |
| `Mod+Ctrl+,` | Noctalia settings |
| `Mod+N` | Do Not Disturb (toggle) |
| `Mod+Alt+L` | Lock screen |

## Screenshots

| Keys | Captures |
| --- | --- |
| `Print` | A region you drag |
| `Mod+Print` | The whole screen |
| `Alt+Print` | The focused window |

## Session and safety

| Keys | Does |
| --- | --- |
| `Mod+Q` | Close the focused window |
| `Mod+Shift+Escape` | Let the app take all keys (games, VMs, remote desktop); again = give them back |
| `Mod+Escape` | Quit Umbriel (log out) |
| `Mod+Shift+/` | This guide |
| `Mod+Alt+/` | Umbriel's built-in list of every bind |

---

Edit this guide: `modules/features/software/umbriel/keybinds.md`.
Edit the binds: `modules/features/software/umbriel/config.toml`.
