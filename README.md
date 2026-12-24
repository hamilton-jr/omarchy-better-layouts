<div align="center">

# Better Layouts for Omarchy

More ways to lay out your windows on [Omarchy](https://omarchy.org/): two new
layouts, a Smart Window Button on every window, and hotkeys to control the
other windows on screen.

</div>

<div align="center">

## Install

</div>

```bash
omarchy plugin add https://github.com/hamilton-jr/omarchy-better-layouts --enable
```

To update it later:

```bash
omarchy plugin update hamilton-jr.better-layouts
```

When you install, Omarchy asks you to confirm and where the bar button goes.
Then a welcome card opens with the recommended settings already picked: press
**Let's Go**.

For real live miniatures in Stage, have the build tools installed
(`omarchy pkg add base-devel`); without them Stage still works, with plain
small windows. Needs Hyprland 0.57 or newer.
[More on installing](docs/GUIDE.md#install).

<div align="center">

## New Layouts

</div>

![Stage: a browser in the middle, numbered terminals as live thumbnails at the sides; thumbnails swap into the middle and back, and the middle narrows and widens](docs/stage.gif)

**Stage**: the window you're working in sits alone in the middle; every other
window is a live miniature at the sides. Hover or click a thumbnail to use it
right there, `SUPER` + drag to swap it into the middle, `SUPER` + right-drag
to resize the middle. [All about Stage](docs/GUIDE.md#stage).

![Master: a browser as the big window on the left, numbered terminals stacked beside it; a terminal swaps in and back, the big window changes width, and a new window opens](docs/master.gif)

**Master**: one big window on the left, the others stacked beside it.

They join Omarchy's own, five in all:

| Layout | What it is |
|---|---|
| **Float** | Every window floats freely, where you put it |
| **Master** | One big window on the left, the others stacked beside it |
| **Scroll** | Windows side by side in a row you scroll through |
| **Stage** | The window you're in alone in the middle, the others as live thumbnails at the sides |
| **Tile** | The screen split between all the windows |

- **Switch** with `SUPER + L`, or with the **bar button**: it names the
  workspace's layout, and a click opens the layout menu (arrows or `j` `k`,
  `Enter` to pick). It can show just its icon, for a shorter bar.
- **Every layout has a main spot** (Stage's middle, Master's left, Scroll's
  right column, Tile's biggest window): the window you're working in takes it
  when you change layout.
- **One layout per workspace**: the welcome card can give workspaces 1 to 5
  one each.

<div align="center">

## AI Badges

</div>

<div align="center">

| Badge | Meaning |
|:---:|:---:|
| `!` | Permission |
| `?` | Question |
| ✓ | Done |
| ⚙ (bar only) | At work |

</div>

![AI Badges: Claude Code in the side windows; a question mark and an exclamation mark appear on top of two of them and go away with focus; on another workspace, workspace 2's number on the bar turns into a cog, then a check mark](docs/agents.gif)

Run Claude Code, Codex or Pi in a few windows and keep working: Better Layouts
tells you which one needs you.

- **On the window**: a window off the main spot gets a badge at its top centre
  when its agent is done or needs you. It goes away when you focus the window.
- **On the bar**: when that window is on another workspace, the badge takes
  the place of that workspace's number on the bar, until you've seen it.

The agents report through hooks you add once:

```bash
~/.config/omarchy/plugins/hamilton-jr.better-layouts/hooks/install-agent-hooks.py
```

[All about the badges](docs/GUIDE.md#ai-agent-badges).

<div align="center">

## Smart Window Button

</div>

<img src="docs/window-button.png" align="right" width="120" alt="The Smart Window Button: Omarchy's logo in a small square in the top-right corner of a window">

One button with Omarchy's logo in the top-right corner of every window. It
shows when the mouse gets there (or always, or never: your choice), and does
everything with the mouse:

| Mouse | Does |
|---|---|
| **Left click** | Closes the window |
| **Left drag** | Moves the window; its place stays empty and nothing else moves until you drop it |
| **Wheel up** | Brings the window to the layout's main spot; already there, maximizes it |
| **Wheel down** | Minimizes it to a small tab in the bottom-right corner; a click on the tab brings it back |
| **Right click** | Lets the window float in the middle (**Semi**: loose windows over a tiled workspace); on a floating window, tiles it back |
| **Right double click** | Hides the button, to reach the app under it |

Floating windows can wear it too, in place of Omarchy's title bar, and they
get the focus by a click, not by the mouse passing over them.
[All about the Smart Window Button](docs/GUIDE.md#window-buttons).

<div align="center">

## Control Other Windows

</div>

**Control the other windows on screen**, to clear the view around the one
you're working in:

| Key | Does |
|---|---|
| `SUPER + DELETE` | Close all the other windows |
| `SUPER + PAGE_DOWN` | Minimize all the other windows |
| `SUPER + PAGE_UP` | Bring back the minimized windows |
| `SUPER + INSERT` | Turn the minimized tiled windows into tabs |

<div align="center">

## Hotkeys

</div>

**Layouts and windows:**

| Key | Does |
|---|---|
| `SUPER + L` / `SUPER + ALT + L` | Next / previous layout |
| `SUPER + SHIFT + L` | The layout menu |
| `SUPER + T` | Float the window in the middle, or tile it back |
| `SUPER + ALT + F` | Move the window to the layout's main spot (again: maximize it) |
| `SUPER + END` | [Open behind](docs/GUIDE.md#open-behind): new windows open behind the one you're in |

Every key can be changed: see [the keys](docs/GUIDE.md#the-keys).

<div align="center">

## Settings

</div>

A middle click on the bar button opens the settings card: the bar button's
look, the Smart Window Button, floating windows and the default layouts. The rest
is in `~/.config/omarchy/hamilton-jr.better-layouts.json`
([configuration](docs/GUIDE.md#configuration)).

<div align="center">

## Uninstall

</div>

```bash
~/.config/omarchy/plugins/hamilton-jr.better-layouts/uninstall.sh
```

It asks you to confirm, then takes Better Layouts out of Hyprland, the bar and
the AI agents' settings, and gives you back Omarchy's own layouts and keys.
Your settings are kept, in case you come back: add `--purge` to delete them
too. [What it does, step by step](docs/GUIDE.md#uninstall).

<div align="center">

## The Full Guide

</div>

Every detail, every key and how it all works: **[docs/GUIDE.md](docs/GUIDE.md)**.

<div align="center">

## Credits and License

</div>

Better Layouts began as a fork of [Stage](https://github.com/Sulejman/omarchy-stage)
by Sulejman Sarajlija, which brought the Stage layout, its miniature
thumbnails and the screenshots in the guide; Stage was inspired by Scott Jenson's talk
[*Are we really going to use the same Desktop UX forever?*](https://www.youtube.com/watch?v=V7AfAcQwLW0).
[What changed since](docs/GUIDE.md#changes-from-stage).

The AI agent badges took their idea from [Spaces](https://github.com/tornikegomareli/omarchy-spaces)
by Tornike Gomareli, which shows on the bar when an agent works, needs you or
is done.

[MIT license](LICENSE).

*Vibe coded with love.*

*Free software spirit: feel free to use, copy or fork this. Just make me proud.*
