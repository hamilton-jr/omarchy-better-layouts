# Better Layouts: The Full Guide

Everything about [Better Layouts](../README.md), in detail: each layout, the
Smart Window Button, the bar button and its menus, the keys, the settings file, how
it works and what to do when something goes wrong. For a quick look and the
install command, see the [README](../README.md).

- [The layouts](#the-layouts): [Stage](#stage), [Master](#master),
  [dragging](#dragging-in-tile-master-and-scroll), [Float](#float-once-every-window-is-tiled),
  [floating a window](#floating-a-window-outside-float), [Semi](#semi),
  [minimized loose windows](#minimized-loose-windows),
  [AI agent badges](#ai-agent-badges), [Smart Window Button](#smart-window-button)
- [Keys](#keys), [control other windows](#control-other-windows) and
  [open behind](#open-behind)
- [The bar button](#the-bar-button) and [its menu](#the-bar-buttons-menu)
- [Welcome card and workspace layouts](#welcome-card-and-workspace-layouts)
- [Dock as a launcher](#dock-as-a-launcher)
- [Configuration](#configuration)
- [Install](#install), [requirements](#requirements), [uninstall](#uninstall)
- [How it works](#how-it-works), [changes from Stage](#changes-from-stage),
  [troubleshooting](#troubleshooting)

## The Layouts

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
- **The maximize** of the [Smart Window Button](#smart-window-button) (the wheel up), and
  Omarchy's maximize key (`SUPER + ALT + F`) on the focused window, move the
  window to the main spot and focus it. In Scroll only that window goes,
  out of its column into a column of its own at the end; in Tile, of two
  windows the same size, the left one (or the top one) is the main one. The
  cursor then waits hidden over the middle of the window's new place.
- **Tiling a maximized window** again (the title bar's `◫`, or `SUPER + T`)
  is the way back: it comes out of maximized and takes the main spot, focused,
  with the cursor hidden over it, instead of staying maximized in front of
  the windows it now tiles with. On a Float workspace the tile button works
  as before.

A layout change goes straight to the new layout, so the windows move once.
From Stage to Float, the windows float where Stage drew them: the middle
window stays big in the middle, and the thumbnails stay small at the sides.

After a layout change, the mouse cursor waits hidden in the middle of the
screen. It shows again from there when the mouse moves. After the maximize
button or key moves a window to the main spot, it waits the same way over
the middle of that window, so it comes back over the window you brought
there. Omarchy's "layout
set" notification is turned off, but its warnings still show.

### Stage

In Stage, thumbnails are as big as the space allows. A few windows get one
column of large thumbnails on each side. More columns appear only when a
column gets crowded, each one further out a bit smaller. Thumbnails keep
their spot: bringing a window into the middle swaps it with the middle
window, and nothing else moves. Closing a window moves nothing either, the
middle one included: its spot stays empty, and a new window takes the first
empty spot (the middle first). A thumbnail brought to an empty middle leaves
its own spot empty.

A new window opens straight in the middle, and the middle window becomes a
thumbnail: the windows already there take their places at once, without
sliding across the screen, so only the new window animates as it opens. With
[open behind](#open-behind) on, it opens as the first thumbnail instead.

| Any window can take the middle | Narrow the middle and the thumbnails get more room |
|---|---|
| ![An image viewer in the middle](stage-image.png) | ![A narrow editor in the middle with two thumbnail columns per side](stage-narrow.png) |

On a Stage workspace:

| Key | Action |
|---|---|
| Hover over or click a thumbnail | Focus it (it stays where it is) |
| Wheel up on a thumbnail's [Smart Window Button](#smart-window-button), or `SUPER + ALT + F` | Swap it into the middle |
| `SUPER` + drag a window | Move it by mouse. Stage has three drop areas: the middle, the thumbnails on the left, and the thumbnails on the right. Dropped in the middle, the window takes the middle; dropped on a side, it swaps places with the thumbnail under the pointer, or with the nearest thumbnail on that side. Dropped back where it was, nothing changes. While you drag, its place stays empty and nothing else moves |
| `SUPER` + right-drag a window | Resize the middle column, which stays centred, as Omarchy's resize keys do. Drag a thumbnail towards the middle to narrow it; drag the middle window towards a side to widen it (the side of the window you grabbed). The column's edge follows the pointer; dragging up or down does nothing |
| `SUPER + arrows` | Move focus without moving any window (you can type into a thumbnail) |
| `SUPER + SHIFT + arrows` | Move the focused window: it swaps places with the window next to it that way and keeps the focus. From the middle, `LEFT` / `RIGHT` send it to the nearest thumbnail's spot on that side (that thumbnail takes the middle); from a thumbnail, toward the middle brings it back, and away from it moves it to the next column out. `UP` / `DOWN` move it within its column |
| `ALT + TAB` / `ALT + SHIFT + TAB` | Hold `ALT` and tap `TAB` to move the highlight across the thumbnails (left side first, then right; `SHIFT` goes back). Release `ALT` to open the highlighted one |
| `SUPER + -` / `SUPER + =` | Widen / narrow the middle window (add `ALT` for a small step, `CTRL` for a big one). The thumbnails use the space that's left |

### Master

Master is Hyprland's master layout: the master window on the left, the other
windows stacked beside it. Changing a workspace to Master makes the window
you're working in the master. Switching to a Master workspace focuses its
master.

Better Layouts remembers which workspaces are in Stage or Master, how wide each
Stage workspace's middle window is, and where each window sits in Stage,
across config reloads. Which workspaces are in Stage or Master, and the
middle window's width, are kept across logins too.

### Dragging in Tile, Master and Scroll

While you `SUPER` + drag a tiled window (or drag it by the
[Smart Window Button](#smart-window-button), without the key), its place
stays empty and nothing else moves. Hyprland lets the window float for the drag, at another size,
but it looks just as it did: its app keeps the size it had and is drawn to
fit the drag's box, as Stage's thumbnails are, so it doesn't lay itself out
again, and it gets no title bar (in every layout, Stage too). Where you drop
it decides the rest, going by the layout as you see it:

| Layout | Dropped on another window |
|---|---|
| Tile | It splits that window |
| Master | It swaps places with that window, which moves into the empty place. Dropped on the master, it becomes the master |
| Scroll | Near that window's left or right edge (the outer 30%), it opens a new column on that side; elsewhere it joins that window's column, above or below it, by the half you drop it on. These are Hyprland's own rules |

Dropped back on its empty place, or where there's no window, it goes back
there. Dropped on another monitor, the workspace there takes it the Hyprland
way.

### Float, Once Every Window Is Tiled

In Float, the title bar's tile button (or `SUPER + T`) tiles one window; the
workspace stays in Float, so new windows would still open floating. When you
tile the last floating window, or close it and only tiled windows are left,
Better Layouts switches the workspace to the tiled layout those windows are
in: Tile, or Master or Scroll when the workspace was floated from one of them.
The bar button says so, new windows open tiled, and the
windows stay where they are.
An empty workspace stays in Float.

### Floating a Window Outside Float

In Tile, Scroll, Master or Stage, `SUPER + T` (or a right click on the
Smart Window Button) lets the focused window float where a new window opens in Float, at
the same size: 64% of the screen's width (1100 px at most) by 68% of its
height (760 px at most), in the middle of the monitor. Hyprland on its own
would put it back where it last floated, or leave it where it was tiled.

A second window floated this way opens a step (36 px) down and to the right
of the first, as Float steps its new windows, so the two never cover each
other exactly; up to four steps, then the middle again. On a Float workspace
the key works as in Omarchy.

**Tiled again where it floats.** `SUPER + T` or a right click on the Smart
Window Button tiles a floating window again where it is, as if you dragged it
there and let go: it goes by where the window's middle is.

| Layout | Where it lands |
|---|---|
| Tile | It splits the window under its middle and takes the half its middle is over |
| Master | It takes that window's place in the order, which moves one down; the others keep theirs, so the master stays the master unless the window was over it |
| Scroll | It takes that window's place on screen |
| Stage | It takes the place of the thumbnail it covers most (a tenth of it at least), which takes its place at the end of the thumbnails; covering none, it takes the middle, and the middle window becomes a thumbnail |

Over no window, it goes where the layout puts it. Omarchy's title bar `◫`
does the same, going by the pointer on the title bar; a layout change that
tiles many windows at once leaves them where the layout puts them.

The Smart Window Button's maximize (the wheel up), on the window in the layout's main spot,
goes through the same step first: the window comes loose in the middle, then
is maximized, so it covers the workspace in front of the others and keeps a
title bar to put it back with.

### Semi

A workspace is **Semi** while some of its windows are tiled and some float
because you let them: with `SUPER + T` or the Smart Window Button in Tile, Scroll,
Master or Stage, or by tiling some windows of a Float workspace. Dialogs and
apps that float on their own account (a file picker, a popup) don't count,
nor do minimized windows: a loose window minimized into its
[bubble](#minimized-loose-windows) leaves the workspace, so minimizing the last
loose one ends Semi, and bringing it back from its bubble starts it again.

Semi is a state, not a layout you can pick: the bar button shows
**Semi** in place of the layout's name, and nothing else changes.
The menus, `SUPER + L` and `SUPER + T` keep working from the layout the tiled
windows are in. `scripts/layout-semi.sh` prints `semi` for the active
workspace (or the one given) when it is Semi.

### Minimized Loose Windows

A window that was floating when you minimized it (let loose in Semi, or on a
Float workspace) waits as a bubble at the bottom of the screen,
while you are on the workspace it came from. Click a bubble and the window
comes back where `SUPER + T` lets a window loose: in the middle, at Float's
size (stepped down and right when the middle is taken), in front of the others
and focused.

| Mouse on a bubble | Does |
|---|---|
| click | Brings the window back to the middle |
| wheel up | Brings it back maximized; the wheel down on its Smart Window Button then puts it in the middle |
| wheel down | Puts it out of sight: no bubble, only the small dot under the bar button's icon |

One turn of the wheel is one step, however long: a bubble that comes under the
pointer as another one goes waits for the next turn. A window put out of sight
still floats: `SUPER + PAGE_UP` brings it back loose, where it was, and
`SUPER + INSERT` gives it its bubble again. The dot is there while
[the dock only launches apps](#dock-as-a-launcher); otherwise the window is
still in the dock.

- **What it looks like:** a circle with the app's icon, as big as the dock's
  icons. With the pointer over it, it grows a little and the window's title
  shows above it, to tell two windows of one app apart.
- The bubbles stand in a row from the bottom-left corner, each new one to the
  right of the last, and close up when one goes. The row skips the dock's
  place in the middle, even while the dock is hidden, and goes on in the
  bottom-right corner, then in a second row above. On a screen too narrow for
  that, it stands above the dock.
- They have the title bars' colours and the border of a window without focus
  (Hyprland's `general:border_size` and the first colour of
  `general:col.inactive_border`), following Hyprland's settings when they
  change. They are hidden behind a fullscreen or maximized window, but for a
  maximized one beside [a dock that keeps its room](#dock-as-a-launcher).
- **It flies there:** a window minimized while you watch shrinks into its
  bubble, and a click on a bubble grows the window back out of it to the middle.
  What flies is a plain box in the title bars' colour (no picture of the
  window), from the window's size and place to the bubble's: 450 ms into the
  bubble, 300 ms back out. With Hyprland's animations turned off
  (`omarchy toggle animations`) the bubbles just appear and the windows come
  straight back.
- The dock still lists the window too, and brings it back the dock's way,
  unless [it only launches apps](#dock-as-a-launcher).
- The Smart Window Button's minimize (the wheel down) lets a tiled window float first, so it gets a
  bubble too. Tiled windows minimized another way (a key, Omarchy's minimize)
  get no bubble; the dock (or `SUPER + PAGE_UP`) brings them back as before.
  `SUPER + INSERT` turns the workspace's minimized tiled windows into loose
  ones: they stay minimized, and get a bubble each, as do the loose ones put
  out of sight.

### AI Agent Badges

When an AI agent (Claude Code, Codex or Pi) running in a window that isn't in
its layout's main spot needs you or is done, a badge appears at the top centre
of the window (where a floating window's title would be, clear of corner
buttons such as the Smart Window Buttons):

| Badge | When |
|---|---|
| `!` | The agent waits for a permission |
| `?` | The agent asked you a question (Claude Code) |
| ✓ | The agent finished its task |

The badge goes away once that window gets focus, and stays away after a shell
restart.

The bar tells you about the other workspaces: on Omarchy's workspace numbers,
the most urgent agent of a workspace (`!`, then `?`, then ✓, then a cog while
an agent is at work) takes the place of its number, at the same size, and the
number comes back when the badge goes. A `!`, `?` or ✓ leaves the bar when
its window has had focus, as the window's badge does; the cog stays while the
agent works. Without Omarchy's workspace numbers on the bar (another
workspace widget instead), the most urgent one shows after the Better Layouts
button's icon, with its workspace's number, and a click on it takes you to
that window.

The badges are Nerd Font icons in the theme's colours, outlined in its
background colour so they read on any window: `!` in its warning colour (its
yellow), `?` in its accent, ✓ in its green (from its `colors.toml`).
`AgentBadge.qml` draws one badge.

| Layout | Main spot (no badge) |
|---|---|
| Stage | The middle window; the thumbnails get badges |
| Tile | The biggest window |
| Master | The master |
| Scroll | The last column (a window scrolled off the screen shows its badge once it's back in view) |
| Float | No badges at all |

Floating windows get badges in the other layouts.

The agents tell their state through hooks, which you add once:

```bash
~/.config/omarchy/plugins/hamilton-jr.better-layouts/hooks/install-agent-hooks.py
```

It adds hooks to Claude Code (`~/.claude/settings.json`) and Codex
(`~/.codex/hooks.json`), and links an extension into Pi
(`~/.pi/agent/extensions/better-layouts.ts`), for the agents you have. Your
other hooks and extensions stay as they are, and each settings file is first
copied to `<file>.better-layouts-backup`. Then restart the agents. Run it again
with `--remove` to take the hooks out; the uninstall script does that too.
Without the hooks there are no badges, and nothing else changes.

The hooks write each agent's state to `~/.local/state/omarchy/ai-agents.json`
(keyed by the address of the agent's window), which a bar widget can read as
well. Nothing polls: the file is watched, and window positions are only asked
of Hyprland while a badge is due.

### Smart Window Button

Omarchy gives every floating window a title bar with four buttons; tiled
windows get none. So Better Layouts gives tiled windows one button, on
hover: move the pointer to a window's top-right corner and a square with
Omarchy's logo shows there, in the title bar's theme colours. It hides again
when the pointer leaves it. Everything is done on it with the mouse:

| On the button | Does |
|---|---|
| click | Closes the window (a plain click: press and let go without moving) |
| press and drag | Moves the window as with `SUPER` + drag ([Dragging in Tile, Master and Scroll](#dragging-in-tile-master-and-scroll), and Stage's three drop areas), so its place stays empty and each layout's drop rules apply, until you let go. It stays tiled |
| wheel up | Maximize: moves the window to the layout's [main spot](#the-layouts) and focuses it: Tile's biggest window, Scroll's last column (out of its column, alone), Stage's middle (a thumbnail swaps with the middle window), Master's master (it swaps with the master). On the window already there, it lets it float, then maximizes it: it fills the workspace in front of the others, with Omarchy's title bar. The title bar's `□` (or a double click on it) brings it back to the middle at Float's size, still floating; its `◫` tiles it back into the main spot |
| wheel down | Minimize: lets the window float first, then sends it to the dock, so it [waits as a bubble](#minimized-loose-windows) and comes back loose in the middle at Float's size. With the dock turned off it does nothing, as Omarchy doesn't minimize then. On a maximized floating window (maximized with the wheel up, in Semi for one) it doesn't minimize: the window goes back to Float's spot and size, in the middle, still floating |
| right click | Lets the window float (as `SUPER + T`), in the middle at Float's size (see [Floating a window outside Float](#floating-a-window-outside-float)); floating, it has Omarchy's title bar, whose `◫` tiles it back. It waits a moment (a third of a second) to tell it from a double click |
| right double click | Puts the button away, to reach the app under it, until you focus another window (or switch workspaces) and come back |

- The button shows no tooltip; the settings card lists what it does (the
  **?** by Smart Window Button).
- **The window you worked in last** on the workspace (the one focused before
  the focused one) is marked: its button's logo has its inner square filled
  in the focused border's colour, so after a new window takes the main spot you
  still see where you were. That button stays shown, on HOVER too.
- Kept from accidents: a click in the first moment after the button shows
  (about a third of a second: the pointer was on its way to the app's own
  corner) does nothing, and so does a long press let go without moving. The
  wheel turned in that first moment is taken for scrolling the app and puts
  the button away. One turn of the wheel does one thing, even on a touchpad.
- Only maximize focuses the window. A Stage thumbnail gets the button too:
  its maximize brings it to the middle, as a right click on it does. Let
  loose (a right click on the button, or `SUPER + T`), a thumbnail floats in
  the middle as a plain window, full size; tiled again, it is a thumbnail
  anew.
- Floating windows keep Omarchy's title bar and get no button, unless the
  settings card's **Floating Windows:** says BUTTON (below). There is none
  on a fullscreen window (a video or a game), behind one, on a window whose
  corner another window covers, or on a window too small for it.
- While hidden, the button takes only a small square (30 × 30) of the
  corner: a click there goes to the button, not to the app.

**Floating windows too.** The settings card's **Floating Windows:** chooses
TITLE BAR (Omarchy's, as before) or BUTTON: every floating window, Layout
Float's included, then gets the Smart Window Button in place of the title bar, so
the app has that room. Same gestures; a drag moves the window as `SUPER` +
drag does, and a right click tiles it back, as the title bar's `◫` does.
With the Smart Window Button on NEVER, floating windows keep the title bar.

The settings card's **Smart Window Button:** chooses HOVER, ALWAYS ON (shown all
the time; a right double click still puts it away from a window) or NEVER.
By hand, `"window_buttons"` in
`~/.config/omarchy/hamilton-jr.better-layouts.json` takes `true`, `"always"`
or `false` (see [Configuration](#configuration)); it applies at once. If you also use a
close-button plugin, keep one of the two.

## Keys

| Key | Action |
|---|---|
| `SUPER + L` | Next layout: Float → Master → Scroll → Stage → Tile → Float |
| `SUPER + ALT + L` | Previous layout, in the same order backwards |
| `XF86Display` | Next layout |
| `SUPER + SHIFT + L` | Open the layout menu |
| `SUPER + DELETE` | Close every other window on the workspace, keeping the focused one |
| `SUPER + PAGE_DOWN` | Minimize every other window on the workspace |
| `SUPER + PAGE_UP` | Bring back every window minimized from the workspace |
| `SUPER + END` | [Open behind](#open-behind) on or off, on this workspace |
| `SUPER + T` | Float or tile the focused window; it floats [in the middle, at Float's size](#floating-a-window-outside-float) |
| `SUPER + INSERT` | The windows minimized from this workspace that were tiled become loose, and [wait as bubbles](#minimized-loose-windows); loose ones put out of sight get their bubble back |
| `SUPER + ALT + F` | Maximize the focused window as the Smart Window Button's [maximize](#smart-window-button) (the wheel up) does: a tiled window goes to the layout's [main spot](#the-layouts); already there, it floats and is maximized. A floating window is maximized or brought back, as in Omarchy |

The menu key opens the [bar button's menu](#the-bar-buttons-menu), or Omarchy's
own when the button is out of view (see [Which menu opens](#which-menu-opens)).

The keys for Stage's thumbnails are under [Stage](#stage). To change the
layout keys, see [Configuration](#configuration).

### Control Other Windows

Control the other windows on screen, to clear the view around the one you're
working in: `SUPER + DELETE` closes them, `SUPER + PAGE_DOWN` minimizes them,
`SUPER + PAGE_UP` brings them back and `SUPER + INSERT` turns the minimized
tiled ones into [bubbles](#minimized-loose-windows).

They work in every layout. They do nothing when the focus is not on the
workspace (for example on the scratchpad), so a whole workspace is never
emptied by accident. Minimizing uses Omarchy's own minimize, so each window
can also come back one at a time from the dock; with the dock turned off,
Omarchy doesn't minimize. `SUPER + PAGE_UP` brings back every window minimized
from that workspace, however it was minimized, and leaves the focus where it
is; in Stage they come back as thumbnails.

### Open Behind

Normally a new window takes the main spot and the focus, and the window you
were in moves aside. With open behind on, a new window opens behind the one
you're in: it doesn't get the focus, and it stays off the main spot, so you
keep working where you were. Handy for something to look at later, such as a
long build in a terminal or a page that is still loading.

`SUPER + END` turns it on or off for the focused workspace; each workspace
keeps its own setting, across restarts, in
`~/.local/state/hypr-stage/open-behind`. On the bar button, an icon after the
layout's name shows which way new windows open (the back window filled when
open behind is on), and a right click on the button turns it on or off too.

| Layout | A new window with open behind on |
|---|---|
| Stage | Becomes the first thumbnail (the one there moves to the end); the middle keeps your window |
| Master | Joins the stack; the master stays the same |
| Scroll | Its column goes before yours, which stays on screen |
| Tile | Takes half of your window's place, to the right or below (Hyprland's `dwindle:force_split = 2`, Omarchy's default) |
| Float | Opens behind your window |

Dialogs still open in front, with the focus: modal windows, such as an app's
confirmations, and portal windows, such as the file chooser.

## The Bar Button

The button shows the active workspace's layout (Float, Master, Scroll, Stage
or Tile, or Other for a layout Better Layouts doesn't know). An icon after
the name shows which way new windows open there: the front window filled when
they open in front (the default), the back one filled when
[open behind](#open-behind) is on.

| On the button | Action |
|---|---|
| Click | Open the layout menu |
| Right click | Open behind on or off, on this workspace (as `SUPER + END`) |
| Wheel up | Bring back every window minimized from this workspace (as `SUPER + PAGE_UP`) |
| Wheel down | Turn this workspace's hidden minimized windows into [bubbles](#minimized-loose-windows) (as `SUPER + INSERT`) |
| Middle click | Open the [settings card](#welcome-card-and-workspace-layouts) |

The button keeps one width whichever name it shows, so the bar doesn't shift
when the layout changes. It follows the focused monitor's workspace and
updates when something changes there (a layout change, a window opening,
closing, floating, tiling or moving, another workspace or monitor), never on a
timer. Resting the pointer on it does nothing.

When the workspace is [Semi](#semi), the button says **Semi** instead of the
layout's name. Semi is only shown, never picked: the menu and `SUPER + L`
keep working from the layout the tiled windows are in, which the menu marks.

**Hiding it.** Move the button into the tray (`omarchy bar move
hamilton-jr.better-layouts --section tray`, or answer NO to the settings
card's last question): Better Layouts keeps working, and the button waits in
the tray's drawer. Taking it off the bar (dragging it away and letting go, or Setup > Plugins
> Disable Plugin) disables the plugin, the way Omarchy treats every plugin
with a bar widget: the layouts go back to Omarchy's own. In case that was by
accident, a notice says so, and its **Turn on again** button puts the button
back where it was, with the layouts (as does Setup > Plugins > Enable
Plugin). Removing the plugin, or restarting the shell, shows no notice.

### The Bar Button's Menu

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
| `Space` | Open behind on or off, on this workspace (as `SUPER + END`); the menu stays open and the icon shows the change |
| `Esc` | Close the menu |

You can also click a layout to apply it. Clicking anywhere else closes the
menu.

### Which Menu Opens

The button's menu opens under the button, so the menu key opens it only when
the button is in view:

| Where the button is | The menu key opens | Clicking the button opens |
|---|---|---|
| In a bar section, bar shown | the button's menu | the button's menu |
| The bar hidden (`omarchy toggle bar`) | Omarchy's menu | (nothing to click) |
| In the tray's drawer | Omarchy's menu, so the drawer stays closed | the button's menu, and the drawer stays open while it's showing |

Omarchy's menu opens in the middle of the screen with the same layouts, in
the same order, and a check mark on the current one. Its cursor starts on
Float. A last row, **Open behind**, turns open behind on or off for the
workspace (the check mark says it's on), and the menu opens again, so you can
still pick a layout.

| Key | Action |
|---|---|
| `Up` / `Down` | Select the previous / next row |
| Typing | Filter the list; `Enter` then picks the first row left |
| `Enter` | Apply the selected layout, or turn open behind on or off |
| `Esc`, or the menu key again | Close the menu |

Typing a few letters and `Enter` is the quickest way through it: `fl` for
Float, `m` for Master, `sc` for Scroll, `st` for Stage, `ti` for Tile and `op`
for Open behind. The button menu's own keys (`Home`, `Page Up`, `Left`,
`Page Down`, `End`, `Right`, `l`, the numbers, `Shift` + `Enter` and `Space`)
don't work in Omarchy's menu: Omarchy draws that menu and keeps its keys.

## Welcome Card and Workspace Layouts

The first time Better Layouts starts, right after you install and enable it,
a welcome card, titled in the letters of the Omarchy logo, lists the main
keys and asks six questions, each already answered as recommended. It sits in the middle of the screen, 80% as tall as a
window alone in Stage and a little wider (96% of its width):

The questions, top to bottom (the ones that matter most first). Each has a
small **?** box at its start: a click on it (or the `?` key)
explains the question; another click, or `Esc`, hides it.

- **Show [Stage] on the bar?** (with a picture of the bar button) Answered as the button is now
  (where the install put it). NO tucks the [bar button](#the-bar-button)
  into the tray, and Better Layouts keeps working; YES puts it back where it
  was (the bar's left section the first time).
- **Bar Widget:** NAME AND ICON (the default: the layout's name and the
  icon) or ICON ONLY (the widget condensed to its icon, for a shorter bar;
  `widget_compact`).
- **Floating Windows:** TITLE BAR (Omarchy's) or BUTTON (the Smart Window Button
  instead, Layout Float's windows too; `floating_button`). The welcome card
  starts on BUTTON.
- **Smart Window Button:** the Smart Window Button on tiled windows (`window_buttons`):
  HOVER shows it on hover, ALWAYS ON all the time, NEVER not at all.
  Three radio boxes, one per answer: a click picks one; `Space` steps
  through the three.
- **Dock Only Launches Apps?** YES makes the dock a plain launcher and keeps
  minimized windows out of it ([Dock as a Launcher](#dock-as-a-launcher),
  `dock_launcher`). The welcome card starts on YES; the settings card shows
  what's set.
- **Set Default Layouts?** Workspaces
  1 → Float, 2 → Master, 3 → Scroll, 4 → Stage and 5 → Tile. Only the empty
  ones change: a workspace with windows keeps its layout, and a notification
  says which ones.

Under the questions, both cards say how to open the settings again: a
middle click on the bar button, pictured as in the first question.

A window alone in Stage, Master or Scroll always takes the main spot; to change
that, set `alone_on_main_spot` in the settings file (see Configuration).

`Space` switches the row under the cursor (`Up`/`Down`, `Tab`, `j`/`k` move
it), and `Enter` or the button beside the questions applies them. The
welcome card has one way out, **Let's Go** (with Omarchy's logo): a click
beside the card, or `Esc`, applies the answers too. The settings card has
two buttons, **Apply Changes** and **Quit** under it: Quit, a click beside
the card or `Esc` closes it without changing anything. The welcome card comes once. To open it again later, as a settings
card, headed Settings, with **Apply Changes** where the welcome card has
**Let's Go** (the layouts switch is on there too, so Apply Changes sets the empty workspaces
1 to 5 again; switch it off to keep them as they are):

```bash
omarchy-shell hamilton-jr.better-layouts setup
```

To see the welcome card again (its **Let's Go** applies the answers too):

```bash
omarchy-shell hamilton-jr.better-layouts welcome
```

The layouts are also set from a terminal:

```bash
cd ~/.config/omarchy/plugins/hamilton-jr.better-layouts
scripts/layout-defaults.sh                  # each workspace's layout
scripts/layout-defaults.sh alphabetical     # 1 Float, 2 Master, 3 Scroll, 4 Stage, 5 Tile
scripts/layout-defaults.sh 3 scroll 4 stage # just the workspaces given
scripts/layout-defaults.sh --empty-only alphabetical  # leave busy workspaces alone
```

An empty workspace only gets its saved layout changed. A workspace with
windows (minimized ones included) is visited and changed the way `SUPER + L`
changes it, so its windows move once, and then you're back on the workspace
you were on. `SUPER + L` still changes any workspace afterwards.

Changing Omarchy's default layout forgets the saved layout of every empty
workspace, but not Stage's own list of workspaces: an empty workspace in
Stage stays in Stage. Run the script again afterwards to put them all back.

## Dock as a Launcher

On Omarchy, the dock launches apps and also keeps track of windows: a left
click goes to an app's open window, even on another workspace, and minimized
windows wait there. With `dock_launcher` on, it only launches apps, for every
app in it:

| Mouse | Does |
|---|---|
| left click | Opens a new window on the workspace you're on |
| middle click | Goes to the app's open window (again: the next one), or opens the app when it has none |
| right click | The app's menu, unchanged |
| left drag | Moves the icon, over the logo to the other side too |

- **Minimized windows stay out of the dock.** One that was floating waits as
  a [bubble](#minimized-loose-windows), and a click there brings it back to the
  middle. One that was tiled is hidden, as is one whose bubble you put away
  with the wheel: a small dot under the bar button's icon says the workspace
  you're on has some. `SUPER + PAGE_UP` brings them back as they were, tiled or
  floating, and `SUPER + INSERT` turns them into bubbles.
- The middle click only goes to windows that aren't minimized; when all of
  an app's windows are, it opens a new one.
- **Only pinned apps show.** Omarchy's dock also shows every open app and has
  no setting to leave those out, so a copy of it takes its place, listed as
  "Dock (Better Layouts)" (`hamilton-jr.better-layouts-dock`), the way
  `omarchy plugin clone` replaces a built-in. It is made from the dock on your
  computer and made again after an Omarchy update; pins, visibility and every
  other dock setting are the same ones, except that it takes no side of the
  screen (below). If an update changes the dock so much
  that the copy can't be made or doesn't load, Omarchy's own comes back, open
  apps included. A dock you turned off or cloned yourself is left alone.
- **Always visible, the dock keeps its room.** With the dock's own visibility
  set to always (Appearance > Dock in the Omarchy menu, or `omarchy dock
  visibility always`), windows end where the dock starts instead of going
  under it as they do with Omarchy's. A maximized window ends there too, and
  the dock stays out beside it; only a fullscreen one covers it. At the bottom,
  the bubbles of minimized windows wait in that same room, over no window. A
  floating window can still be dragged over it. The dock's other visibility
  settings keep no room.
- **The logo in the middle.** One button, as wide as two, takes the place of
  the apps button and always stands at the exact middle of the dock. A click
  opens the Omarchy menu and another closes it, a right click opens the app
  launcher, and a middle click changes its look: the theme's text colour, its
  accent colour, and each of those in the splash screen's shaded bands
  (`dock_logo`). Dragging it moves the whole dock. It can't be removed on its
  own.
- **As many apps on each side.** With an odd number of apps, the button for
  all apps fills in as the first one on the left, and goes when the number is
  even again. A new pin goes to the end, so an app may change sides to keep
  them even. That button does what it does in Omarchy's dock: a click opens
  the launcher, a right click the dock's own options. Without it, those are in
  the Omarchy menu, under Appearance > Dock.
- **Top or bottom only.** The logo is too wide for a dock at a side, so this
  dock doesn't go there: dragged or set to a side, it stays where it is. If
  Omarchy's dock was at a side when you switched this one on, this one starts
  at the bottom. For a dock at a side, switch the option off: Omarchy's own
  comes back and goes anywhere.
- If an Omarchy update changes the dock so that the logo doesn't fit in the
  middle, the dock keeps its apps button on the left and gets a button for the
  Omarchy menu on the right.
- Minimized windows wait on `special:better-layouts-minimized` instead of
  Omarchy's `special:minimized`, so other plugins that list minimized windows
  don't see them. Switching the option off, or disabling or uninstalling
  Better Layouts, puts them back in the dock, and Omarchy's own dock back in
  its place.
- An app that only ever has one window may bring that one forward instead of
  opening another; that's the app's choice.
- Terminal and the AI agents ask Omarchy's dock for a new window on every
  click (`X-Omarchy-Dock-Click` in their launchers). So that the middle click
  goes to their open window too, that line is renamed to
  `X-Better-Layouts-Dock-Click` in the launchers in
  `~/.local/share/applications` while the option is on. Switching it off, or
  disabling or uninstalling Better Layouts, puts the name back.
- The clicks are swapped in the `stagethumbs` Hyprland plugin. Where that can't be
  built, the dock keeps Omarchy's clicks.

## Configuration

Better Layouts reads its settings from
`~/.config/omarchy/hamilton-jr.better-layouts.json`. The file is optional:
without it, the keys are the defaults below, the Smart Window Buttons are on and
a window alone in Stage or Master sits on the main spot.
After changing a key or `alone_on_main_spot`, run `hyprctl reload` to apply;
`"window_buttons"` (`true`, `"always"` or `false`) applies at once.

| Setting | Default | What it does |
|---|---|---|
| `alone_on_main_spot` | `true` | A window alone on a Stage, Master or Scroll workspace sits on the main spot: Stage's middle column, Master's left side at the master's width (Hyprland's `master:always_keep_position`), or Scroll's right column at a column's width, where the right one of two sits (a wide left gap on that workspace while it has one tiled window, `hypr/scroll.lua`: Hyprland always centres a lone column). `false` lets it fill the screen, as Stage and Hyprland do; Better Layouts then leaves Hyprland's setting as it was |
| `float_click_to_focus` | `true` | A floating window (every window in Layout Float, and one let loose in Semi or any layout) gets the focus only when you click it, as on Windows, not when the mouse passes over it; tiled windows keep focus following the mouse. `false`: as Omarchy has it; run `hyprctl reload` after |
| `widget_compact` | `false` | `true`: the bar widget shows only its icon, not the layout's name. Set from the settings card; the widget follows the file at once |
| `floating_button` | `false` | `true`: floating windows (Layout Float's too) get the Smart Window Button in place of Omarchy's title bar (not while `window_buttons` is `false`). Set from the settings card; by hand, run `hyprctl reload` after |
| `dock_launcher` | `false` | `true`: the dock only launches apps: a left click opens a new window, a middle click goes to the open one, only pinned apps show, and minimized windows stay out of it ([Dock as a Launcher](#dock-as-a-launcher)). Set from the welcome or settings card; applies at once |
| `dock_logo` | `"text"` | The look of the logo in the middle of that dock: `"text"`, `"accent"`, `"text-bands"` or `"accent-bands"`. A middle click on the logo steps through them; applies at once |
| `window_buttons` | `true` | The [Smart Window Button](#smart-window-button) on tiled windows: `true` on hover, `"always"` shown all the time (a right double click still puts it away), `false` none | For example:

```json
{
  "keys": {
    "menu": "SUPER + CTRL + L"
  },
  "window_buttons": false
}
```

### The Keys

| Setting | Default | What it does | Omarchy's key it replaces |
|---|---|---|---|
| `next` | `SUPER + L` | Next layout | Omarchy's "Cycle workspace layout", same key |
| `previous` | `SUPER + ALT + L` | Previous layout | Omarchy's "Cycle workspace layout back", same key |
| `display` | `XF86Display` | Next layout | Omarchy's "Cycle workspace layout", same key |
| `menu` | `SUPER + SHIFT + L` | Open the layout menu | none, the key is free in Omarchy |
| `close_others` | `SUPER + DELETE` | Close the workspace's other windows | none, the key is free in Omarchy |
| `minimize_others` | `SUPER + PAGE_DOWN` | Minimize the workspace's other windows | none, the key is free in Omarchy |
| `restore_minimized` | `SUPER + PAGE_UP` | Bring back the workspace's minimized windows | none, the key is free in Omarchy |
| `open_behind` | `SUPER + END` | Open behind on or off, on this workspace | none, the key is free in Omarchy |
| `float` | `SUPER + T` | Float or tile the focused window, floating in the middle at Float's size | Omarchy's "Toggle window floating/tiling", same key |
| `loosen_minimized` | `SUPER + INSERT` | The workspace's minimized tiled windows become loose ones, with a bubble each, and loose ones put out of sight get theirs back | none, the key is free in Omarchy |
| `maximize` | `SUPER + ALT + F` | Maximize the focused window as the maximize button does (a tiled window goes to the layout's main spot first) | Omarchy's "Full width", same key |

A key you leave out of the file keeps its default, and `""` leaves it unbound.
Key names are written as in Omarchy's own bindings: modifiers and the key
joined by ` + `, such as `SUPER + CTRL + L`.

### Example: The Menu on SUPER + CTRL + L

To open the menu with `SUPER + CTRL + L` instead of `SUPER + SHIFT + L`,
write this in `~/.config/omarchy/hamilton-jr.better-layouts.json`:

```json
{
  "keys": {
    "menu": "SUPER + CTRL + L"
  }
}
```

Then run `hyprctl reload`. `SUPER + SHIFT + L` is free again.

**This takes away Omarchy's key for locking the screen.** In Omarchy,
`SUPER + CTRL + L` is "Lock system", and Better Layouts takes the key over.
You can still lock the screen:

- from Omarchy's menu (`SUPER + SPACE`, or `SUPER + ESCAPE` for the system
  menu): System → Lock;
- with the command `omarchy-system-lock`;
- by giving the lock a key of your own in `~/.config/hypr/bindings.lua`, for
  example `o.bind("SUPER + SHIFT + L", "Lock system", "omarchy-system-lock")`.

The same goes for any key: if Omarchy or your own `bindings.lua` already uses
it, Better Layouts takes it over while the plugin is enabled. Check which keys
are in use with `omarchy menu keybindings --print`.

## Install

You need Omarchy with Hyprland 0.57 or newer (see [Requirements](#requirements)).

**1. For real miniatures in Stage** (optional, but recommended), install the
build tools first, if you don't have them:

```bash
omarchy pkg add base-devel
```

Without them Better Layouts works the same; Stage's thumbnails are then
plain small windows ([Miniature thumbnails](#miniature-thumbnails)).

**2. Add the plugin:**

```bash
omarchy plugin add https://github.com/hamilton-jr/omarchy-better-layouts --enable
```

- Omarchy warns that a plugin runs as code inside your shell, and asks you to
  confirm.
- It asks which bar section the [bar button](#the-bar-button) goes in (left
  by default). Pick `tray` to keep it out of sight: Better Layouts works the
  same. Move it later by dragging it on the bar, or with
  `omarchy bar move hamilton-jr.better-layouts --section <section>`.

**3. Answer the welcome card.** A few seconds later the
[welcome card](#welcome-card-and-workspace-layouts) opens in the middle of the
screen, with its questions already answered as recommended. Change any you
like and press **Let's Go**. Closing it with `Esc` changes nothing and it
doesn't come back; open it again any time with a middle click on the bar
button.

**4. Try it:** the bar button names the layout of the workspace you're on;
`SUPER + L` steps through the layouts, and `SUPER + SHIFT + L` opens the
layout menu.

On first start, and whenever the `hyprland` package version changes, the
plugin builds the miniature thumbnails (a few seconds; you get a notification
if the build fails).

**Update** to the newest version with:

```bash
omarchy plugin update hamilton-jr.better-layouts
```

**Turn it off** for a while with `omarchy plugin disable hamilton-jr.better-layouts`
(and back on with `omarchy plugin enable hamilton-jr.better-layouts`), or take
the bar button off the bar: Better Layouts turns off with it. To remove it
completely, see [Uninstall](#uninstall).

Don't run Better Layouts alongside Stage (`io.github.sulejman.stage`): both
provide the Stage layout and the `SUPER + L` key. Disable Stage first with
`omarchy plugin disable io.github.sulejman.stage`. Better Layouts keeps Stage's
saved state (`~/.local/state/hypr-stage`), so your Stage workspaces stay in
Stage.

### The Line in hyprland.lua

When it starts, the plugin adds one line (and a comment) to the end of
`~/.config/hypr/hyprland.lua`:

```lua
pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/plugins/hamilton-jr.better-layouts/hypr/preload.lua") -- better-layouts:preload
```

This line is needed because of how Omarchy saves layouts:

1. Every layout change writes the workspace's layout to a file that Hyprland
   watches.
2. Hyprland then reloads its config, which restarts its Lua from scratch.
3. Stage is a Lua layout, so the reload drops it. Without the line, Stage
   only comes back when the shell loads it again, about 150 ms later. Until
   then, every Stage workspace flashes to another layout.

With the line, Better Layouts loads as part of every config run, so a reload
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

## Miniature Thumbnails

Without the thumbnails plugin, a thumbnail is the real window resized to a
small box, so apps re-lay themselves out for that size. The `stagethumbs`
Hyprland plugin instead keeps telling the app it has its full
middle-of-screen size, and draws that content scaled down. Clicks are scaled
too, so they land where they appear.

Hyprland plugins must be built against the exact Hyprland version that's
running. When Better Layouts starts, it builds `stagethumbs` in its own folder
(`hypr/stagethumbs/`) if the `hyprland` package version or the source has
changed, then loads it with `hyprctl plugin load`. If a build fails, you get
a notification and Stage keeps working with plain thumbnails, while Tile,
Master and Scroll drag the Hyprland way, without the empty place. The build
log is in `hypr/stagethumbs/build.log`.

## Uninstall

```bash
~/.config/omarchy/plugins/hamilton-jr.better-layouts/uninstall.sh
```

The script:

1. takes the line out of `hyprland.lua`, and the AI agent hooks out of the
   agents' settings;
2. removes the plugin with `omarchy plugin remove` (pass `--yes` to skip its
   confirmation);
3. reloads Hyprland, so the layouts and keys are gone and Omarchy's own keys
   are back, then unloads the thumbnails plugin from Hyprland.

Pass `--purge` to also delete the settings file and the saved Stage state
(`~/.local/state/hypr-stage`, with the open behind settings and the badges
already seen); workspaces left in Stage then come back in Scroll. Without
`--purge`, a reinstall finds your Stage workspaces again. The agents' states
(`~/.local/state/omarchy/ai-agents.json`) stay either way, as other bar
widgets may read them; delete the file by hand if nothing else does.

Running `omarchy plugin remove hamilton-jr.better-layouts` on its own does the
same, except for `--purge`, the thumbnails plugin (it stays loaded in
Hyprland until you log out) and the agent hooks: those would be left calling
a script that is gone, so run
`hooks/install-agent-hooks.py --remove` first.

## How It Works

| Path | What it does |
|---|---|
| `Service.qml`, `hypr/service.sh` | Load Better Layouts into the running Hyprland (`hyprctl eval`), add and remove the `hyprland.lua` line, build and load the thumbnails plugin |
| `BarWidget.qml`, `i18n/en.json` | The [bar button](#the-bar-button) and its menu, and their words |
| `ui/Welcome.qml`, `ui/WelcomeToggle.qml`, `ui/KeyButton.qml`, `ui/PixelTitle.qml`, `ui/PixelFont.js` | The welcome and settings card, its question rows, its key-like buttons, and its title in the Omarchy logo's letters |
| `ui/WindowButtons.qml` | The Smart Window Button (Omarchy's logo) in the corner of tiled windows outside Float |
| `ui/MinimizedShelf.qml` | The bubbles of minimized loose windows along the bottom of the screen, and the flight between a window and its bubble |
| `ui/AgentBadges.qml`, `ui/AgentBadge.qml` | The AI agent badges on windows off their layout's main spot, and how one badge looks |
| `hooks/` | The AI agent hooks: `agent-status.py` records a state, `install-agent-hooks.py` adds or removes the hooks, `pi-better-layouts.ts` is the Pi extension |
| `hypr/preload.lua` | What the `hyprland.lua` line runs: loads Better Layouts while the plugin is enabled |
| `hypr/better-layouts.lua` | Loads the pieces below and binds the layout keys from the settings file |
| `hypr/stage.lua` | The Stage layout, the Master step, entering and leaving Stage from any layout, and the main window of Stage and Master (and the maximize button's move there) |
| `hypr/focus.lua` | The main window of Scroll and Tile (and the maximize button's move there) |
| `hypr/cursor.lua` | The hidden cursor after a layout change, and after the maximize button moves a window to the main spot |
| `ui/DockLauncher.qml`, `hypr/minimized.lua`, `dock/` | The dock only launches apps: its clicks, where minimized windows wait, and what goes into the copy of the dock that `hypr/service.sh` makes (its settings, the logo in the middle) |
| `hypr/other-windows.lua` | Close, minimize or bring back the workspace's other windows |
| `hypr/open-behind.lua` | Open behind: new windows without focus and off the main spot, per workspace |
| `hypr/scroll.lua` | Scroll's lone window on the right column: a wide left gap on the workspace while it has one tiled window |
| `hypr/float.lua` | `SUPER + T`, the Smart Window Button's maximize (wheel up) and the maximize key, and a maximized window tiled again (to the main spot): a window floats where Float opens a new one, at its size (and maximize, on the window in the main spot, maximizes it then); also brings minimized loose windows back there |
| `hypr/stagethumbs/` | The miniature thumbnails Hyprland plugin (C++); it also reports hovering, the end of `ALT + TAB` and window drags to the layout, tells the Smart Window Button when a window is being dragged (so it hides until the drop), keeps a dragged window's place empty in Layout Tile, Master and Scroll (and the window looking as it did, without a title bar), begins that drag for the Smart Window Button's drag, and passes resize drags to Stage |
| `scripts/layout-set.sh` | Set a layout: `tile`, `float`, `scroll`, `stage` or `master` |
| `scripts/layout-cycle.sh` | Go `next` / `back` through the layouts in the menu's order |
| `scripts/layout-menu.sh` | The menu key: the bar button's menu, or Omarchy's menu when the button is not in view |
| `scripts/layout-current.sh` | Print the workspace's layout |
| `scripts/layout-semi.sh` | Print `semi` when the workspace is [Semi](#semi) |
| `scripts/open-behind-toggle.sh` | Open behind on or off, on the active workspace (the bar button's right click) |
| `scripts/layout-defaults.sh` | Set the saved layout of the workspaces given (or 1 Float … 5 Tile) |
| `scripts/setup-apply.sh` | What the welcome card's Let's Go (Apply Changes) does |
| `scripts/float-settle.sh` | A Float workspace with every window tiled becomes the tiled layout they are in |
| `scripts/quiet-toggle` | Omarchy's layout toggle without its notification, plus the main window and the cursor |
| `scripts/quiet/omarchy-notification-send` | Stands in for Omarchy's notifier during a layout change: drops the "layout set" notice, passes the warnings on |
| `uninstall.sh` | The [uninstall](#uninstall) script |

To tune Stage, edit the `cfg` table at the top of `hypr/stage.lua`, then run
`hyprctl reload`. It holds the middle window's aspect and its min/max share
of the screen, the thumbnail opacity, the selection border, and how long the
swap highlight lasts. Updates replace the file, so keep a note of your
changes.

## Changes from Stage

Better Layouts started from Stage v1.1.0 and adds:

- A layout cycle (`SUPER + L`, `SUPER + ALT + L`) and a layout menu key,
  configurable, and a bar button with its own layout menu.
- A main window for every layout. The focused window takes it on a layout
  change, and it gets the focus when you switch to a workspace.
- Entering Stage from any layout, and leaving it for any layout, in one
  move. Stage to Float keeps the arrangement.
- `SUPER + L` on a workspace that was floated from Scroll goes to the next
  layout instead of jumping to Stage.
- Hovering over or clicking a thumbnail focuses it; the Smart Window Button's
  wheel up (or `SUPER + ALT + F`) swaps it into the middle. Right clicks and
  `SUPER + RETURN` work as everywhere else (Stage took them for this).
- A window alone on a Stage workspace stays in the middle column instead of
  filling the screen (setting `alone_on_main_spot`).
- `SUPER + SHIFT + arrows` move the focused window in Stage, as they swap
  windows in Omarchy's other layouts.
- `SUPER` + drag moves a window between Stage's three areas (middle, left
  thumbnails, right thumbnails); the thumbnails plugin reports the drag to
  the layout.
- `SUPER` + right-drag resizes Stage's middle column (the thumbnails plugin
  passes the sideways motion to the layout; Hyprland does nothing with a
  resize drag in a Lua layout).
- `SUPER` + drag in Layout Tile, Master and Scroll too: while you drag, the
  window's place stays empty and nothing else moves. On the drop, going by
  the layout as you saw it, the window splits the window under the pointer
  (Tile), swaps places with it (Master), or follows Hyprland's own rules
  (Scroll: a new column near its left or right edge, else into its column).
  Dropped back on its empty place, or where there's no window, it goes back
  there.
- A tiled window being dragged looks just as it did, in any layout. Hyprland
  floats it for the drag at another size, so the app would lay itself out
  again, and Omarchy's title bar goes on floating windows. The thumbnails
  plugin keeps telling the app the size it had and draws it to fit, as it
  does Stage's thumbnails, and tags the window until the drop so a window
  rule keeps the bar off.
- Stage keeps where each window sits across config reloads (which every
  layout change on a workspace with a saved layout sets off), so entering
  Stage puts the focused window in the middle there too.
- New windows open in the middle again on Hyprland 0.57, which numbers focus
  reasons as bit flags.
- No "layout set" notifications, and the cursor waits hidden in the middle
  after a layout change.
- Better Layouts loads on every config run through one line in `hyprland.lua`,
  so reloads don't flash Stage workspaces.
- Stage's manual install (`install.sh` and its hooks) is gone: Better Layouts
  is a plugin only.

And these, which Stage has nothing like:

- A Float workspace whose windows are all tiled becomes the tiled layout
  they are in ([Float, once every window is tiled](#float-once-every-window-is-tiled)).
- Keys to [control the other windows](#control-other-windows) on screen: close, minimize or bring them back
  (`SUPER + DELETE`, `SUPER + PAGE_DOWN`, `SUPER + PAGE_UP`).
- [Open behind](#open-behind) (`SUPER + END`), per workspace.
- A [Smart Window Button](#smart-window-button) on tiled windows, on hover, with
  Omarchy's logo: click closes, drag moves (as `SUPER` + drag does), the
  wheel maximizes (up) and minimizes (down), a right click floats.
- `SUPER + T` (or a right click on the Smart Window Button) lets a window loose in the middle, at
  Float's size ([Floating a window outside Float](#floating-a-window-outside-float));
  minimize from the Smart Window Buttons lets it loose first, and so does
  maximize on the window in the layout's main spot.
- The Smart Window Button's maximize (the wheel up) moves any other tiled window to its layout's
  main spot and focuses it, a Stage thumbnail too (it gets the button now);
  the cursor waits hidden over it, as after a layout change. Omarchy's
  maximize key (`SUPER + ALT + F`, "Full width") does the same. A maximized
  window tiled again (the title bar's `◫` or `SUPER + T`) comes out of
  maximized and takes the main spot, rather than staying in front.
- [Semi](#semi): a workspace with tiled and loose windows is named so on the
  bar button.
- [Minimized loose windows](#minimized-loose-windows) wait as bubbles in
  a row from the bottom-left corner, shrinking into them and growing back out, and
  `SUPER + INSERT` turns minimized tiled windows into loose ones. The wheel
  over a bubble maximizes the window or puts it out of sight.
- [AI agent badges](#ai-agent-badges) for Claude Code, Codex and Pi, with
  their hooks.

## Troubleshooting

- Errors inside the Stage layout's callbacks are logged to
  `~/.local/state/hypr-stage/errors.log`, because Hyprland's red error bar is
  cleared on every reload.
- To check for key conflicts with your own bindings, run
  `omarchy menu keybindings --print`.
- If the menu key opens Omarchy's menu instead of the bar button's, the bar
  is hidden or the button is in the tray's drawer. To use the button's menu,
  show the bar (`omarchy toggle bar`) and put the button in a bar section with
  `omarchy bar move hamilton-jr.better-layouts --section left`.
- If the layouts are gone, check that the bar button is still on the bar (in
  a section or in the tray): taken off the bar, Better Layouts is off.
- If the layouts don't come back after a reload, check that the
  `better-layouts:preload` line is at the end of `~/.config/hypr/hyprland.lua`,
  after your own bindings.

## Languages

Better Layouts is in English for now. The bar button's words are in
`i18n/en.json`, the shell's catalog format, so other languages can be added
one file at a time.

## Credits and License

See the end of the [README](../README.md#credits-and-license).
