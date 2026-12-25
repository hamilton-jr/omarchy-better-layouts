<div align="center">

# Better Layouts for Omarchy

</div>

More ways to lay out your windows on [Omarchy](https://omarchy.org/): two new
layouts, a Smart Window Button on every window, and hotkeys to control the
other windows on screen.

<div align="center">

## Install

</div>

```bash
omarchy plugin add https://github.com/hamilton-jr/omarchy-better-layouts --enable
```

<div align="center">

## Update

</div>

```bash
omarchy plugin update hamilton-jr.better-layouts
```

<div align="center">

## New Layouts

</div>

<div align="center">

### Layout Stage

</div>

![Stage: a browser in the middle, numbered terminals as live thumbnails at the sides; thumbnails swap into the middle and back, and the middle narrows and widens](docs/stage.gif)

<div align="center">

### Layout Master

</div>

![Master: a browser as the big window on the left, numbered terminals stacked beside it; a terminal swaps in and back, the big window changes width, and a new window opens](docs/master.gif)

They join Omarchy's own, five in all:

| Layout | What it is |
|---|---|
| **Float** | Every window floats freely, where you put it |
| **Master** | One big window on the left, the others stacked beside it |
| **Scroll** | Windows side by side in a row you scroll through |
| **Stage** | The window you're in alone in the middle, the others as live thumbnails at the sides |
| **Tile** | The screen split between all the windows |

**Every layout has a main spot** (Stage's middle, Master's left, Scroll's
right column, Tile's biggest window): the window you're working in takes it
when you change layout.

<div align="center">

## Open Behind Option

</div>

New windows open in front, in the main spot. Right click the bar button to
have them [open behind](docs/GUIDE.md#open-behind) the one you're in instead,
so you keep working where you were.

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

The plugin also provides AI indicators that call your attention:

- **On the window**: a badge on top, until you focus it.
- **On the bar**: on another workspace, the badge replaces its number.

Claude Code, Codex and Pi report through hooks you add once:

```bash
~/.config/omarchy/plugins/hamilton-jr.better-layouts/hooks/install-agent-hooks.py
```

[All about the badges](docs/GUIDE.md#ai-agent-badges).

<div align="center">

## Smart Window Button

</div>

<img src="docs/window-button.png" align="right" width="120" alt="The Smart Window Button: Omarchy's logo in a small square in the top-right corner of a window">

One top-right button for your windows on Hyprland. Floating windows can wear
it too, in place of Omarchy's title bar. It controls everything through mouse
actions:

| Mouse | Does |
|---|---|
| **Left click** | Closes the window |
| **Left click and hold** | Moves the window |
| **Wheel up** | Tiled windows go to the main spot, then maximize |
| **Wheel down** | Minimizes it to a bubble |
| **Right click** | Toggles tiled or floating |
| **Right double click** | Hides the button |

The window you worked in last shows a filled square in its logo.
[All about the Smart Window Button](docs/GUIDE.md#smart-window-button).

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
| `SUPER + INSERT` | Turn the hidden minimized windows into bubbles |
| **Wheel up** on the bar button | Same as `SUPER + PAGE_UP` |
| **Wheel down** on the bar button | Same as `SUPER + INSERT` |

<div align="center">

## Dock as a Launcher

</div>

**The dock only launches apps**: it shows just the ones you pinned, and
minimized windows stay out of it. It works for every app, Terminal and the AI
agents too.

**The omarchy logo is the button in the middle**, with your apps on both
sides, as many on one as on the other. With an odd number of apps, the button
for all apps fills in on the left.

| Mouse on the logo | Does |
|---|---|
| **Left click** | Opens the Omarchy menu |
| **Right click** | Opens the app launcher |
| **Middle click** | Changes its look: the theme's text or accent colour, plain or shaded |
| **Drag** | Moves the dock to the top or the bottom of the screen |

**Set to Always Visible, the dock keeps its own room**: windows end above it,
maximized ones too, and the bubbles of minimized windows wait beside it.

![The dock as a launcher: a click on the dock opens a calculator, another opens the file manager; both shrink into bubbles in the bottom-left corner, a bubble shows its title, a click brings its window back, a click on the logo in the middle of the dock opens the Omarchy menu, a right click the app launcher, a middle click changes its look, and the wheel up on the other bubble brings its window back maximized](docs/dock.gif)

| Mouse on an app | Does |
|---|---|
| **Left click** | Opens a new window on this workspace |
| **Middle click** | Goes to the app's open window |
| **Right click** | The app's menu, as before |

| Minimized window | Waits |
|---|---|
| **Floating** | As a bubble with its app's icon, in a row from the bottom-left corner |
| **Tiled** | Hidden, with a small dot under the bar button's icon; `SUPER + PAGE_UP` brings it back |

| Mouse on a bubble | Does |
|---|---|
| **Click** | Brings the window back to the middle |
| **Wheel up** | Brings it back maximized |
| **Wheel down** | Hides the bubble, leaving only the dot |

This dock stands at the top or the bottom of the screen. For one at a side,
switch the option off and Omarchy's own dock is back.

It's one of the welcome card's questions, and can be switched on or off in
the settings. [All about it](docs/GUIDE.md#dock-as-a-launcher).

<div align="center">

## Hotkeys

</div>

**Layouts and windows:**

| Key | Does |
|---|---|
| `SUPER + L` | Next layout |
| `SUPER + ALT + L` | Previous layout |
| `SUPER + SHIFT + L` | The layout menu |
| `SUPER + T` | Float the window in the middle, or tile it back |
| `SUPER + ALT + F` | Move the window to the layout's main spot (again: maximize it) |
| `SUPER + END` | [Open behind](docs/GUIDE.md#open-behind): new windows open behind the one you're in |

Every key can be changed: see [the keys](docs/GUIDE.md#the-keys).

<div align="center">

## Settings

</div>

A middle click on the bar button opens the settings card: the bar button's
look, the Smart Window Button, floating windows, the dock's clicks and the
default layouts. The rest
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
