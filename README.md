# Better Layouts for Omarchy

More ways to lay out your windows on [Omarchy](https://omarchy.org/): a
layout for every workspace, a Stage with live thumbnails, and one smart button
on every window.

![Stage: a browser in the middle, other windows as thumbnails on both sides](preview.png)

## Install

```bash
omarchy plugin add https://github.com/hamilton-jr/omarchy-better-layouts --enable
```

Omarchy asks you to confirm and where the bar button goes. Then a welcome
card opens with the recommended settings already picked: press **Let's Go**.

For real live miniatures in Stage, have the build tools installed
(`omarchy pkg add base-devel`); without them Stage still works, with plain
small windows. Needs Hyprland 0.57 or newer.
[More on installing](docs/GUIDE.md#install).

## What you get

### Five layouts, one key away

| Layout | What it is |
|---|---|
| **Float** | Every window floats freely, where you put it |
| **Master** | One big window on the left, the others stacked beside it |
| **Scroll** | Windows side by side in a row you scroll through |
| **Stage** | The window you're in alone in the middle, the others as live thumbnails at the sides |
| **Tile** | The screen split between all the windows |

`SUPER + L` steps through them, and the window you're working in takes the
new layout's main spot. The welcome card can give workspaces 1 to 5 one
layout each.

### Stage

The window you're working in sits alone in the middle; every other window is
a live miniature at the sides. Hover or click a thumbnail to use it right
there, `SUPER` + drag to swap it into the middle, `SUPER` + right-drag to
resize the middle. [All about Stage](docs/GUIDE.md#stage).

### The window button

One button with Omarchy's logo in the top-right corner of every window,
shown when the mouse gets there (or always, or never):

```
       ┌─▸ left button: click to close or drag to move
Mouse ─┼─▸ wheel: roll up to maximize or down to minimize
       └─▸ right button: click to float/tile or double click to hide
```

Floating windows can wear it too, in place of Omarchy's title bar.
[All about the window button](docs/GUIDE.md#window-buttons).

### The bar button

It names the workspace's layout. Left click opens the layout menu (arrows or
`j` `k`, `Enter` to pick), right click turns [open behind](docs/GUIDE.md#open-behind)
on or off, middle click opens the settings. It can show just its icon, for a
shorter bar.

### And a few more

- **Semi**: let a window float over a tiled workspace (`SUPER + T` or a right
  click on the window button); floating windows get the focus by click, not
  by hover.
- **Minimized loose windows** wait as small tabs in the bottom-right corner.
- **Open behind**: on a workspace of your choice, new windows open behind the
  one you're in.
- **AI agent badges**: a window off the main spot shows when its agent
  (Claude Code, Codex, Pi) is done or needs you.
- **Drag without the shuffle**: while you drag a tiled window, its place
  stays empty and nothing else moves.

## Keys

| Key | Does |
|---|---|
| `SUPER + L` / `SUPER + ALT + L` | Next / previous layout |
| `SUPER + SHIFT + L` | The layout menu |
| `SUPER + T` | Float the window in the middle, or tile it back |
| `SUPER + ALT + F` | Move the window to the layout's main spot (again: maximize it) |
| `SUPER + DELETE` | Close the workspace's other windows |
| `SUPER + PAGE_DOWN` / `SUPER + PAGE_UP` | Minimize / bring back the workspace's other windows |
| `SUPER + END` | Open behind on or off |

Every key can be changed: see [the keys](docs/GUIDE.md#the-keys).

## Settings

A middle click on the bar button opens the settings card: the bar button's
look, the window button, floating windows and the default layouts. The rest
is in `~/.config/omarchy/hamilton-jr.better-layouts.json`
([configuration](docs/GUIDE.md#configuration)).

**Update** with `omarchy plugin update hamilton-jr.better-layouts`.
**Uninstall** with
`~/.config/omarchy/plugins/hamilton-jr.better-layouts/uninstall.sh`
([what it does](docs/GUIDE.md#uninstall)).

## The full guide

Every detail, every key and how it all works: **[docs/GUIDE.md](docs/GUIDE.md)**.

## Credits and license

Better Layouts began as a fork of [Stage](https://github.com/Sulejman/omarchy-stage)
by Sulejman Sarajlija, which brought the Stage layout, its miniature
thumbnails and the screenshots here; Stage was inspired by Scott Jenson's talk
[*Are we really going to use the same Desktop UX forever?*](https://www.youtube.com/watch?v=V7AfAcQwLW0).
[What changed since](docs/GUIDE.md#changes-from-stage).

[MIT license](LICENSE).

*Vibe coded with love.*

*Free software spirit: feel free to use, copy or fork this. Just make me proud.*
