# Better Layouts Widget for Omarchy

> **Requires [Better Layouts](https://github.com/<you>/omarchy-better-layouts).**
> Install it first: `omarchy plugin add https://github.com/<you>/omarchy-better-layouts --enable`

A layout button on the bar for
[Better Layouts](https://github.com/<you>/omarchy-better-layouts). It shows the
active workspace's layout (Float, Master, Scroll, Stage or Tile, or Other for
a layout Better Layouts doesn't know) and opens a layout menu under it that
you can drive from the keyboard.

An icon after the layout's name shows which way new windows open on the
workspace: the front window filled when they open in front (the default), the
back one filled when Better Layouts' open behind is on (`SUPER + END`: new
windows open behind the one you're in). A right click
on the widget turns open behind on or off for the workspace, like
`SUPER + END`.

The widget keeps one width whichever name it shows, so the bar doesn't shift
when the layout changes. It follows the focused monitor's workspace and
updates when something changes there (a layout change, a window opening,
closing, floating, tiling or moving, another workspace or monitor), never on a
timer.

When the workspace is **Semi** (some windows tiled, some you let loose with
`SUPER + T` or the window buttons, or a Float workspace where you tiled some),
the widget says **Semi** instead of the layout's name. Semi is only shown,
never picked: it isn't in the menu, and `SUPER + L` and the menu keep working
from the layout the tiled windows are in, which the menu marks with its check
mark. Dialogs and apps that float on their own don't make a workspace Semi,
nor do minimized windows: a loose window minimized into its tab leaves the
workspace, so minimizing the last loose one ends Semi, and bringing it back
from its tab starts it again.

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

Without Better Layouts, the widget shows "Layout" and opens no menu. The
widget has no tooltip: resting the pointer on it does nothing.

## Keys at a glance

| Key | Action | Needs the widget |
|---|---|---|
| `SUPER + L` | Next layout: Float → Master → Scroll → Stage → Tile → Float | no |
| `SUPER + ALT + L` | Previous layout, in the same order backwards | no |
| `XF86Display` | Next layout | no |
| `SUPER + SHIFT + L` | Open the layout menu | for the widget's menu (see [Which menu opens](#which-menu-opens)) |
| Click the widget | Open the widget's menu | yes |
| Right-click the widget | Open behind on or off, on this workspace (as `SUPER + END`) | yes |
| `SUPER + END` | Open behind on or off, on this workspace; the icon on the widget shows it | no |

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
| A layout's first letter (`f`, `m`, `s`, `t`) | Select the next layout whose name starts with it; `s` twice goes from Scroll to Stage |
| `Enter`, `Right` or `l` | Apply the selected layout |
| `Shift` + `Enter`, `Right` or `l` | Apply the selected layout and keep the menu open, to try another |
| `1` to `5` | Apply the layout on that row right away (`1` Float, `2` Master, `3` Scroll, `4` Stage, `5` Tile) |
| `Space` | Open behind on or off, on this workspace (as `SUPER + END`); the menu stays open and the icon on the widget shows the change |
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
Float. A last row, **Open behind**, turns open behind on or off for the
workspace (as `SUPER + END`; the check mark says it's on), and the menu opens
again, so you can still pick a layout.

| Key | Action |
|---|---|
| `Up` / `Down` | Select the previous / next row |
| Typing | Filter the list; `Enter` then picks the first row left |
| `Enter` | Apply the selected layout, or turn open behind on or off |
| `Esc`, or the menu key again | Close the menu |

Typing a few letters and `Enter` is the quickest way through it: `fl` for
Float, `m` for Master, `sc` for Scroll, `st` for Stage, `ti` for Tile and `op`
for Open behind. The filter looks inside the names too, so a single `t` or `o`
still keeps Float first.

The widget menu's own keys (`Home`, `Page Up`, `Left`, `Page Down`, `End`,
`Right`, `l`, the numbers, `Shift` + `Enter` and `Space`) don't work in
Omarchy's menu. Omarchy draws that menu and keeps its keys, so a plugin can't
add any.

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

## Languages

The widget follows Omarchy's language, in English and Portuguese. The layout
names are Better Layouts' own and stay the same in both; only Other reads
Outro in Portuguese. The menu sorts the names in the language's order, so the
rows, their numbers and the letter keys stay as listed above.

## Uninstall

```bash
omarchy plugin remove hamilton-jr.better-layouts-widget
```

Better Layouts keeps working, and its menu key goes back to opening Omarchy's
menu.

## License

MIT. See [LICENSE](LICENSE).
