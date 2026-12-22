# More Layouts for Omarchy

More workspace layouts for [Omarchy](https://omarchy.org/) on Hyprland, and a
faster way to move between them.

- **Stage**: the window you're working in sits alone in the middle of the
  screen. Every other window becomes a live thumbnail at the sides.
- **Master**: Hyprland's master layout, with one big window on the left.
- Omarchy's own **Tile**, **Float** and **Scroll** layouts. Omarchy and
  Hyprland call them dwindle, floating and scrolling.
- A **layout menu** on the bar that you can drive from the keyboard, and a
  **layout cycle** that follows the menu's order, forward and back.
- Every layout has a **main window**, and the window you're working in takes
  that spot.

More Layouts is a fork of [Stage](https://github.com/Sulejman/omarchy-stage)
by Sulejman Sarajlija. Stage brought the Stage layout, its miniature
thumbnails and the Master step to Omarchy. See
[Changes from Stage](#changes-from-stage).

![Stage: a browser in the middle, other windows as thumbnails on both sides](docs/stage.png)

## The layouts

| Layout | What it is | Main window |
|---|---|---|
| **Float** | Omarchy's floating workspace: every window floats, with a titlebar | none |
| **Master** | Hyprland's master layout | the master, on the left |
| **Scroll** | Omarchy's scrolling layout: columns side by side | the last column, on the right |
| **Stage** | one window in the middle, the rest as thumbnails at the sides | the one in the middle |
| **Tile** | Omarchy's tiling (dwindle) layout | the biggest window |

The main window works the same way in every layout:

- **Switching to a workspace** (`SUPER + 1…9`, or sliding between workspaces)
  focuses that workspace's main window. A window you pick yourself, with
  `ALT + TAB`, the dock or a click, keeps the focus.
- **Changing the layout** of a workspace moves the focused window (the one
  you're working in) to the new layout's main spot. It keeps the focus.

A layout change goes straight to the new layout, so the windows move once.
From Stage to Float, the windows float where Stage drew them: the middle
window stays big in the middle, and the thumbnails stay small at the sides.

After a layout change, the mouse cursor waits hidden in the middle of the
screen. It shows again from there when the mouse moves. Omarchy's "layout
set" notification is turned off, but its warnings still show.

### Stage

In Stage, thumbnails are as big as the space allows. A few windows get one
column of large thumbnails on each side. More columns appear only when a
column gets crowded, each one further out a bit smaller. Thumbnails keep
their spot: bringing a window into the middle swaps it with the middle
window, and nothing else moves.

| Any window can take the middle | Narrow the middle and the thumbnails get more room |
|---|---|
| ![An image viewer in the middle](docs/stage-image.png) | ![A narrow editor in the middle with two thumbnail columns per side](docs/stage-narrow.png) |

More Layouts remembers which workspaces are in Stage or Master, and how wide
each Stage workspace's middle window is, across reloads and logins.

## Keys

| Key | Action |
|---|---|
| `SUPER + L` | Next layout: Float → Master → Scroll → Stage → Tile → Float |
| `SUPER + ALT + L` | Previous layout, in the same order backwards |
| `XF86Display` | Next layout |
| `SUPER + SHIFT + L` | Open the layout menu |

In the layout menu:

| Key | Action |
|---|---|
| `Up` / `Down` (`k` / `j`) | Select the previous / next layout |
| `Home` | Select Float |
| `Page Up` | Select Master |
| `Left` | Select Scroll |
| `Page Down` | Select Stage |
| `End` | Select Tile |
| `Enter`, `Right` or `l` | Apply the selected layout |
| `Esc` | Close the menu |

The menu lists the layouts in alphabetical order, with a check mark on the
current one. You can also open it by clicking the bar widget.

### Where the menu opens

The layout menu belongs to the bar widget and opens under it. Where the menu
key opens it depends on where the widget is:

- **In a bar section**: the widget's menu, under the widget, like any bar
  panel.
- **With the bar hidden** (`omarchy toggle bar`): the layouts in Omarchy's
  own menu (below), since the widget isn't on screen.
- **In the tray's drawer**: the layouts in Omarchy's own menu (below), so
  the key doesn't have to open the drawer. Clicking the widget in the drawer
  still opens the widget's menu under the tray, and the drawer stays open
  while it is.
- **Off the bar**: the layouts in Omarchy's own menu.

Omarchy's menu opens in the middle of the screen. It works with `Up` /
`Down`, `Enter` and `Esc`, and typing filters the list (`st` for Stage). Its
cursor starts on Float, and a check mark shows the current layout. The widget
menu's own keys (`Home`, `Page Up`, `Left`, `Page Down`, `End`, `Right`, `l`)
don't work there. Press the menu key again to close it.

The cycle keys (`SUPER + L`, `SUPER + ALT + L`) never need the widget.

On a Stage workspace:

| Key | Action |
|---|---|
| Hover over or click a thumbnail | Focus it (it stays where it is) |
| Right-click a thumbnail | Swap it into the middle |
| `SUPER + RETURN` | Swap the focused thumbnail into the middle (with any other window focused, it opens a terminal as usual) |
| `SUPER + arrows` | Move focus without moving any window (you can type into a thumbnail) |
| `ALT + TAB` / `ALT + SHIFT + TAB` | Hold `ALT` and tap `TAB` to move the highlight across the thumbnails (left side first, then right; `SHIFT` goes back). Release `ALT` to open the highlighted one |
| `SUPER + -` / `SUPER + =` | Widen / narrow the middle window (add `ALT` for a small step, `CTRL` for a big one). The thumbnails use the space that's left |

### Changing the keys

Write the keys you want in `~/.config/omarchy/hamilton-jr.more-layouts.json`:

```json
{
  "keys": {
    "next": "SUPER + L",
    "previous": "SUPER + ALT + L",
    "menu": "SUPER + CTRL + L",
    "display": "XF86Display"
  }
}
```

A key you leave out keeps its default, and `""` leaves it unbound. If Omarchy
already uses a key, More Layouts takes it over. For example,
`SUPER + CTRL + L` above replaces Omarchy's "Lock system", which is still in
the system menu. Run `hyprctl reload` to apply your changes.

## Install

```bash
omarchy plugin add https://github.com/<you>/omarchy-more-layouts --enable
```

The layout widget goes on the left of the bar. To move it, run
`omarchy bar move hamilton-jr.more-layouts`.

On first start, and whenever the `hyprland` package version changes, the
plugin builds the miniature thumbnails (a few seconds). Update with
`omarchy plugin update hamilton-jr.more-layouts`.

Don't run More Layouts alongside Stage (`io.github.sulejman.stage`): both
provide the Stage layout and the `SUPER + L` key. Disable Stage first with
`omarchy plugin disable io.github.sulejman.stage`. More Layouts keeps Stage's
saved state (`~/.local/state/hypr-stage`), so your Stage workspaces stay in
Stage.

### The line in hyprland.lua

When it starts, the plugin adds one line (and a comment) to the end of
`~/.config/hypr/hyprland.lua`:

```lua
pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/plugins/hamilton-jr.more-layouts/hypr/preload.lua") -- more-layouts:preload
```

This line is needed because of how Omarchy saves layouts:

1. Every layout change writes the workspace's layout to a file that Hyprland
   watches.
2. Hyprland then reloads its config, which restarts its Lua from scratch.
3. Stage is a Lua layout, so the reload drops it. Without the line, Stage
   only comes back when the shell loads it again, about 150 ms later. Until
   then, every Stage workspace flashes to another layout.

With the line, More Layouts loads as part of every config run, so a reload
changes nothing on screen.

The line is safe to leave behind: it loads nothing while the plugin is
disabled, and nothing once the plugin folder is gone. It is removed anyway:

- by the plugin itself, when you disable or remove it
  (`omarchy plugin disable` or `omarchy plugin remove`);
- by `uninstall.sh`.

A shell restart keeps the line. If you delete it by hand, the plugin adds it
again the next time it starts.

## Requirements

- Omarchy with Hyprland **0.57 or newer**. Stage is a Hyprland Lua layout,
  and focus handling follows 0.57's focus reasons.
- Optional, for real miniatures: `base-devel` (`make` and `g++`). Hyprland's
  headers come with the `hyprland` package. Without them, Stage still works,
  and its thumbnails are plain small windows.

## Miniature thumbnails

Without the thumbnails plugin, a thumbnail is the real window resized to a
small box, so apps re-lay themselves out for that size. The `stagethumbs`
Hyprland plugin instead keeps telling the app it has its full
middle-of-screen size, and draws that content scaled down. Clicks are scaled
too, so they land where they appear.

Hyprland plugins must be built against the exact Hyprland version that's
running. When More Layouts starts, it builds `stagethumbs` in its own folder
(`hypr/stagethumbs/`) if the `hyprland` package version or the source has
changed, then loads it with `hyprctl plugin load`. If a build fails, you get
a notification and Stage keeps working with plain thumbnails. The build log
is in `hypr/stagethumbs/build.log`.

## Uninstall

```bash
~/.config/omarchy/plugins/hamilton-jr.more-layouts/uninstall.sh
```

The script:

1. takes the line out of `hyprland.lua`;
2. removes the plugin with `omarchy plugin remove` (pass `--yes` to skip its
   confirmation);
3. reloads Hyprland, so the layouts and keys are gone and Omarchy's own keys
   are back.

Pass `--purge` to also delete the settings file and the saved Stage state
(`~/.local/state/hypr-stage`). Without `--purge`, a reinstall finds your
Stage workspaces again. The thumbnails plugin stays loaded, idle, until you
log out.

Running `omarchy plugin remove hamilton-jr.more-layouts` on its own does the
same, except for `--purge`.

## How it works

| Path | What it does |
|---|---|
| `Service.qml`, `hypr/service.sh` | Load More Layouts into the running Hyprland (`hyprctl eval`), add and remove the `hyprland.lua` line, build and load the thumbnails plugin |
| `hypr/preload.lua` | What the `hyprland.lua` line runs: loads More Layouts while the plugin is enabled |
| `hypr/more-layouts.lua` | Loads the pieces below and binds the layout keys from the settings file |
| `hypr/stage.lua` | The Stage layout, the Master step, entering and leaving Stage from any layout, and the main window of Stage and Master |
| `hypr/focus.lua` | The main window of Scroll and Tile |
| `hypr/cursor.lua` | The hidden cursor after a layout change |
| `hypr/stagethumbs/` | The miniature thumbnails Hyprland plugin (C++) |
| `BarWidget.qml`, `i18n/` | The bar widget and the layout menu |
| `scripts/layout-set.sh` | Set a layout: `tile`, `float`, `scroll`, `stage` or `master` |
| `scripts/layout-cycle.sh` | Go `next` / `back` through the layouts in the menu's order |
| `scripts/layout-menu.sh` | The menu key: the widget's menu, or Omarchy's menu when the bar is hidden or the widget is in the tray's drawer or off the bar |
| `scripts/layout-current.sh` | Print the workspace's layout |
| `scripts/quiet-toggle` | Omarchy's layout toggle without its notification, plus the main window and the cursor |

To tune Stage, edit the `cfg` table at the top of `hypr/stage.lua`, then run
`hyprctl reload`. It holds the middle window's aspect and its min/max share
of the screen, the thumbnail opacity, the selection border, and how long the
swap highlight lasts. Updates replace the file, so keep a note of your
changes.

## Changes from Stage

More Layouts started from Stage v1.1.0 and adds:

- A layout menu on the bar, and a layout cycle in the menu's order
  (`SUPER + L`, `SUPER + ALT + L`), with configurable keys. The menu key
  opens Omarchy's menu when the bar is hidden or the widget is in the tray's
  drawer or off the bar.
- A main window for every layout. The focused window takes it on a layout
  change, and it gets the focus when you switch to a workspace.
- Entering Stage from any layout, and leaving it for any layout, in one
  move. Stage to Float keeps the arrangement.
- `SUPER + L` on a workspace that was floated from Scroll goes to the next
  layout instead of jumping to Stage.
- Hovering over or clicking a thumbnail focuses it, right-clicking swaps it
  into the middle, and `SUPER + RETURN` swaps a focused thumbnail in.
- New windows open in the middle again on Hyprland 0.57, which numbers focus
  reasons as bit flags.
- No "layout set" notifications, and the cursor waits hidden in the middle
  after a layout change.
- More Layouts loads on every config run through one line in `hyprland.lua`,
  so reloads don't flash Stage workspaces.
- Stage's manual install (`install.sh` and its hooks) is gone: More Layouts
  is a plugin only.

## Troubleshooting

- Errors inside the Stage layout's callbacks are logged to
  `~/.local/state/hypr-stage/errors.log`, because Hyprland's red error bar is
  cleared on every reload.
- To check for key conflicts with your own bindings, run
  `omarchy menu keybindings --print`.
- If the menu key opens Omarchy's menu instead of the widget's, the bar is
  hidden, or the widget is in the tray's drawer or not on the bar. To use
  the widget's menu, show the bar (`omarchy toggle bar`) and put the widget
  in a bar section with
  `omarchy bar move hamilton-jr.more-layouts --section left`.
- If the layouts don't come back after a reload, check that the
  `more-layouts:preload` line is at the end of `~/.config/hypr/hyprland.lua`,
  after your own bindings.

## Credits

- [Stage](https://github.com/Sulejman/omarchy-stage) by Sulejman Sarajlija:
  the Stage layout, the miniature thumbnails, the Master step and the
  screenshots in `docs/`.
- Stage was inspired by Scott Jenson's talk
  [*Are we really going to use the same Desktop UX forever?*](https://www.youtube.com/watch?v=V7AfAcQwLW0)
  (The KDE Community), which questions whether desktop window management has
  to stay the way it is.

## License

MIT. See [LICENSE](LICENSE). Stage's copyright notice is kept, as its license
requires.
