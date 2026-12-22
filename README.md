# More Layouts Widget for Omarchy

> **Requires [More Layouts](https://github.com/<you>/omarchy-more-layouts).**
> Install it first: `omarchy plugin add https://github.com/<you>/omarchy-more-layouts --enable`

The bar widget for [More Layouts](https://github.com/<you>/omarchy-more-layouts):
it shows the active workspace's layout on the bar (Float, Master, Scroll,
Stage or Tile), and opens a layout menu under it that you can drive from the
keyboard.

It is optional: More Layouts works without it, with its layout cycle on
`SUPER + L` and its menu key opening the layouts in Omarchy's own menu. With
this widget on the bar, the menu key opens the widget's menu instead.

## Install

Install More Layouts first, then the widget:

```bash
omarchy plugin add https://github.com/<you>/omarchy-more-layouts --enable
omarchy plugin add https://github.com/<you>/omarchy-more-layouts-widget --enable
```

The widget's install asks which bar section to put it in (left by default).
Move it later by dragging it on the bar, or with
`omarchy bar move hamilton-jr.more-layouts-widget --section <section>`.

Without More Layouts, the widget shows "Layout" and opens no menu; its
tooltip says More Layouts is needed.

## The layout menu

Click the widget, or press More Layouts' menu key (`SUPER + SHIFT + L` by
default). The menu lists the layouts in alphabetical order, with a check mark
on the current one, and opens on it.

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

The layout changes the way More Layouts changes it: straight to the new
layout, with the focused window in the layout's main spot.

The menu key opens this menu when the widget is in a bar section of a shown
bar. With the bar hidden, or the widget in the tray's drawer, the key opens
the layouts in Omarchy's own menu instead; clicking the widget in the drawer
still opens this menu.

## Uninstall

```bash
omarchy plugin remove hamilton-jr.more-layouts-widget
```

More Layouts keeps working, and its menu key goes back to Omarchy's menu.

## License

MIT. See [LICENSE](LICENSE).
