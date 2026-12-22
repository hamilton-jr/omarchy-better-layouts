# Better Layouts Widget for Omarchy

> **Requires [Better Layouts](https://github.com/<you>/omarchy-better-layouts).**
> Install it first: `omarchy plugin add https://github.com/<you>/omarchy-better-layouts --enable`

A layout button on the bar for
[Better Layouts](https://github.com/<you>/omarchy-better-layouts). It shows the
active workspace's layout (Float, Master, Scroll, Stage or Tile) and opens a
layout menu under it that you can drive from the keyboard.

An icon after the layout's name shows which way new windows open on the
workspace: the front window filled when they open in front (the default), the
back one filled when Better Layouts' open behind is on (`SUPER + END`: new
windows open behind the one you're in). The tooltip says so too. A right click
on the widget turns open behind on or off for the workspace, like
`SUPER + END`.

Better Layouts' README explains the layouts themselves. This one is the guide to
the keys and menus that change them.

## Install

Install Better Layouts first, then the widget:

```bash
omarchy plugin add https://github.com/<you>/omarchy-better-layouts --enable
omarchy plugin add https://github.com/<you>/omarchy-better-layouts-widget --enable
```

The widget's install asks which bar section to put it in (left by default).
Move it later by dragging it on the bar, or with
`omarchy bar move hamilton-jr.better-layouts-widget --section <section>`.

Without Better Layouts, the widget shows "Layout" and opens no menu; its
tooltip says Better Layouts is needed.

## Keys at a glance

| Key | Action | Needs the widget |
|---|---|---|
| `SUPER + L` | Next layout: Float → Master → Scroll → Stage → Tile → Float | no |
| `SUPER + ALT + L` | Previous layout, in the same order backwards | no |
| `XF86Display` | Next layout | no |
| `SUPER + SHIFT + L` | Open the layout menu | for the widget's menu (see [Which menu opens](#which-menu-opens)) |
| Click the widget | Open the widget's menu | yes |
| Right-click the widget | Open behind on or off, on this workspace (as `SUPER + END`) | yes |

These keys belong to Better Layouts, and you can change them (see
[Changing the keys](#changing-the-keys)). A layout change works the same way
whichever key you use: it goes straight to the new layout, and the window
you're working in moves to the layout's main spot.

## The widget's menu

The menu lists the layouts in alphabetical order, with a check mark on the
current one. It opens with the current layout selected, so pressing `Enter`
right away changes nothing.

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

You can also click a layout to apply it. Clicking anywhere else closes the
menu.

## Which menu opens

The widget's menu opens under the widget, so the menu key opens it only when
the widget is in view:

| Where the widget is | The menu key opens | Clicking the widget opens |
|---|---|---|
| In a bar section, bar shown | the widget's menu | the widget's menu |
| The bar hidden (`omarchy toggle bar`) | Omarchy's menu | (nothing to click) |
| In the tray's drawer | Omarchy's menu, so the drawer stays closed | the widget's menu, and the drawer stays open while it's showing |
| Off the bar, or the widget not installed | Omarchy's menu | (nothing to click) |

Omarchy's menu opens in the middle of the screen with the same layouts, in
the same order, and a check mark on the current one. Its cursor starts on
Float.

| Key | Action |
|---|---|
| `Up` / `Down` | Select the previous / next layout |
| Typing | Filter the list (`st` for Stage, `ti` for Tile) |
| `Enter` | Apply the selected layout |
| `Esc`, or the menu key again | Close the menu |

The widget menu's own keys (`Home`, `Page Up`, `Left`, `Page Down`, `End`,
`Right`, `l`) don't work in Omarchy's menu.

## Changing the keys

The keys are Better Layouts' settings, in
`~/.config/omarchy/hamilton-jr.better-layouts.json`; Better Layouts' README has
the full list under Configuration. For example, to open the menu with
`SUPER + CTRL + L` instead of `SUPER + SHIFT + L`:

```json
{
  "keys": {
    "menu": "SUPER + CTRL + L"
  }
}
```

Then run `hyprctl reload`.

**This takes away Omarchy's key for locking the screen** (`SUPER + CTRL + L`
is Omarchy's "Lock system"). You can still lock from Omarchy's menu
(System → Lock), with `omarchy-system-lock`, or by giving the lock a key of
your own in `~/.config/hypr/bindings.lua`, for example
`o.bind("SUPER + SHIFT + L", "Lock system", "omarchy-system-lock")`.

## Uninstall

```bash
omarchy plugin remove hamilton-jr.better-layouts-widget
```

Better Layouts keeps working, and its menu key goes back to opening Omarchy's
menu.

## License

MIT. See [LICENSE](LICENSE).
