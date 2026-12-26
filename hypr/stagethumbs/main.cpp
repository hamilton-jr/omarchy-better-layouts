// stagethumbs: true miniatures for the Lua "stage" layout (hypr/stage.lua in Better Layouts, from Stage).
//
// The layout gives thumbnail windows a small box. Normally the app is then
// resized to that box and re-lays itself out with full-size text. Instead,
// for windows the layout marks with hl.plugin.stagethumbs.set(), this plugin:
//   - keeps telling the app it has its full (middle-of-screen) size,
//   - draws that full-size content scaled down into the small box,
//   - scales pointer coordinates so clicks land where they appear,
//   - redraws the whole thumbnail whenever the app updates,
//   - tells the layout which thumbnail the pointer is over, so it can
//     highlight it (Hyprland has no hover event for Lua),
//   - tells the layout when ALT is released after Alt+Tab, so its switcher
//     can open the highlighted window (a release bind would be cancelled by
//     the TAB presses in between),
//   - tells the layout which tiled window is being dragged (SUPER + drag)
//     and where it was dropped, so the window keeps its slot during the drag
//     and lands in the area it was dropped on (Better Layouts),
//   - does the same for Hyprland's own dwindle, master and scrolling layouts
//     (Layout Tile, Master and Scroll): the dragged window's place stays
//     empty until the drop (Better Layouts),
//   - tags a dragged tiled window for the drag, so Better Layouts' window rule
//     keeps Omarchy's floating title bar off it while Hyprland floats it, and
//     draws it scaled down at the size it had, like a thumbnail, instead of
//     letting the app lay itself out again for the drag's smaller box,
//   - passes the sideways motion of a resize drag (SUPER + right drag) to the
//     layout, which widens or narrows the middle column (Better Layouts),
//   - begins that same drag for the window buttons' move button
//     (hl.plugin.stagethumbs.move), ending it when the left button is let go,
//   - swaps the left and middle clicks on the icons of Omarchy's dock, when
//     asked to (hl.plugin.stagethumbs.dock): left opens a new window, middle
//     goes to the open one.
//
// The thumbnails only act on tiled, non-fullscreen windows on a workspace
// whose layout is lua:stage, so a window moved elsewhere goes back to normal
// by itself.

#define WLR_USE_UNSTABLE

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>
#include <hyprland/src/layout/target/WindowTarget.hpp>
#include <hyprland/src/layout/space/Space.hpp>
#include <hyprland/src/layout/algorithm/Algorithm.hpp>
#include <hyprland/src/layout/supplementary/WorkspaceAlgoMatcher.hpp>
#include <hyprland/src/render/pass/SurfacePassElement.hpp>
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/render/ElementRenderer.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/algorithm/tiled/dwindle/DwindleAlgorithm.hpp>
#include <hyprland/src/layout/algorithm/tiled/master/MasterAlgorithm.hpp>
#include <hyprland/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/history/WindowHistoryTracker.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/shared/complex/ComplexDataTypes.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/render/pass/BorderPassElement.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleApplicator.hpp>
#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

#include <unordered_map>
#include <optional>
#include <algorithm>
#include <expected>
#include <ranges>
#include <format>
#include <cmath>
#include <cstdio>
#include <ctime>
#include <initializer_list>

using Desktop::View::CWindow;

static HANDLE                                  PHANDLE = nullptr;
static const std::string                       LAYOUT  = "lua:stage";

// window address -> size the app is told it has
static std::unordered_map<uintptr_t, Vector2D> g_full;

static CFunctionHook*                          g_hkSendSize   = nullptr;
static CFunctionHook*                          g_hkUV         = nullptr;
static CFunctionHook*                          g_hkTexBox     = nullptr;
static CFunctionHook*                          g_hkFocus      = nullptr;
static CFunctionHook*                          g_hkMotion     = nullptr;
static CFunctionHook*                          g_hkDamage     = nullptr;

// thumbnail under the pointer (0: none), and the pending report of it to Lua
static uintptr_t                               g_hovered = 0;
static UP<SEventLoopDoLaterLock>               g_hoverReport;

// a tiled stage window being dragged, and the pending reports of the drag
static CFunctionHook*                          g_hkDragBegin = nullptr;
static CFunctionHook*                          g_hkDragEnd   = nullptr;
static PHLWINDOWREF                            g_dragged;
static bool                                    g_draggedOnStage = false;
static UP<SEventLoopDoLaterLock>               g_dropReport;
// Better Layouts' window button can't follow a window while it's dragged
// (Hyprland tells nothing until the drop), so the drag is announced to the
// shell as custom events: "better-layouts:drag <address>" when a move or a
// resize begins, "better-layouts:drop" when it ends. The button hides
// meanwhile, and comes back at the window's new place.
static UP<SEventLoopDoLaterLock>               g_dragNotice;
static bool                                    g_dragAnnounced = false;

static void announceDrag(const std::string& data) {
    g_dragNotice = g_pEventLoopManager->doLaterLock(
        [data] { HyprlandAPI::invokeHyprctlCommand("eval", std::format("hl.dispatch(hl.dsp.event('{}'))", data)); });
}

// The tiled window being dragged carries this tag until the drag ends.
// Hyprland floats it meanwhile, and Omarchy's title bar goes on floating
// windows; Better Layouts' window rule for this tag keeps the bar off it.
static const std::string                       DRAG_TAG = "better-layouts-dragging";
static PHLWINDOWREF                            g_dragTagged;
static CHyprSignalListener                     g_dragEndedListener;
// The size its app had when the drag began. Hyprland floats it smaller for
// the drag; the app keeps that size and is drawn scaled down into the box,
// as a thumbnail is, so it looks just as it did instead of laying itself out
// again for the drag.
static std::optional<Vector2D>                 g_dragFull;

// a tiled stage window being resized by a drag: where the pointer grabbed it,
// the sideways motion not reported yet, and the pending report of it
static PHLWINDOWREF                            g_resized;
static double                                  g_resizeGrabX = 0;
static double                                  g_resizeDx    = 0;
static CFunctionHook*                          g_hkResize    = nullptr;
static UP<SEventLoopDoLaterLock>               g_resizeReport;

// set by watch_alt(): report the next ALT release to the switcher
static bool                                    g_watchAlt = false;
static UP<SEventLoopDoLaterLock>               g_altReport;
static CHyprSignalListener                     g_keyListener;

// The full size of a window currently shown as a Stage thumbnail, if it is one.
static std::optional<Vector2D> thumbSize(const CWindow* w) {
    if (!w || g_full.empty())
        return std::nullopt;

    const auto it = g_full.find(reinterpret_cast<uintptr_t>(w));
    if (it == g_full.end())
        return std::nullopt;

    if (w->isFloating() || w->backend().isX11())
        return std::nullopt;

    const auto& ws = w->m_workspace;
    if (!ws)
        return std::nullopt;
    const auto space = ws->space();
    if (!space || !space->algorithm() || !space->algorithm()->tiledAlgo())
        return std::nullopt;

    if (Fullscreen::controller()->isFullscreen(w->m_self.lock()))
        return std::nullopt;

    if (Layout::Supplementary::algoMatcher()->getNameForTiledAlgo(space->algorithm()->tiledAlgo().get()) != LAYOUT)
        return std::nullopt;

    return it->second;
}

// The size the app is told it has while the window is drawn smaller than
// that: a Stage thumbnail, or a tiled window being dragged.
static std::optional<Vector2D> fullSize(const CWindow* w) {
    if (g_dragFull && w && w == g_dragTagged.get() && w->isFloating() && !w->backend().isX11())
        return g_dragFull;
    return thumbSize(w);
}

static PHLWINDOW windowOf(SP<CWLSurfaceResource> surface) {
    if (!surface)
        return nullptr;
    const auto wl = Desktop::View::CWLSurface::fromResource(surface);
    if (!wl)
        return nullptr;
    return CWindow::fromView(wl->view());
}

// thumbnail box size / full size, per axis
static std::optional<Vector2D> shrink(const CWindow* w) {
    const auto full = fullSize(w);
    if (!full || full->x < 1 || full->y < 1)
        return std::nullopt;
    const auto box = w->getWindowMainSurfaceBox().size();
    if (box.x < 1 || box.y < 1)
        return std::nullopt;
    return box / *full;
}

// --- size reported to the app ----------------------------------------------

typedef void (*sendWindowSizeFn)(Layout::CWindowTarget*, bool);
static void hkSendWindowSize(Layout::CWindowTarget* self, bool force) {
    const auto window = self ? self->window() : nullptr;
    if (window) {
        if (const auto full = fullSize(window.get())) {
            const auto monitor = window->m_monitor.lock();
            if (monitor) {
                const auto pos = window->position(Desktop::View::IGeometric::GEOMETRIC_GOAL);
                window->backend().configure(CBox{pos.x, pos.y, full->x, full->y}, monitor, force);
                return;
            }
        }
    }
    ((sendWindowSizeFn)g_hkSendSize->m_original)(self, force);
}

// --- drawing ---------------------------------------------------------------

// Hyprland crops a buffer that is larger than its window instead of scaling
// it. For thumbnails, show the whole buffer (respecting any viewport crop the
// app asked for) so it gets squeezed into the box.
typedef void (*calcUVFn)(Render::IElementRenderer*, Render::CRenderContext&, PHLWINDOW, SP<CWLSurfaceResource>, PHLMONITOR, bool, const Vector2D&, const Vector2D&, bool);
static void hkCalculateUVForSurface(Render::IElementRenderer* self, Render::CRenderContext& ctx, PHLWINDOW window, SP<CWLSurfaceResource> surface, PHLMONITOR monitor, bool main,
                                    const Vector2D& projSize, const Vector2D& projSizeUnscaled, bool fixMisaligned) {
    ((calcUVFn)g_hkUV->m_original)(self, ctx, window, surface, monitor, main, projSize, projSizeUnscaled, fixMisaligned);

    if (!window || !surface || !fullSize(window.get()))
        return;

    Vector2D uvTL{0, 0}, uvBR{1, 1};
    if (surface->m_current.viewport.hasSource) {
        const auto& buffer = surface->m_current.bufferSize;
        const auto& source = surface->m_current.viewport.source;
        if (buffer.x > 0 && buffer.y > 0) {
            uvTL = {source.x / buffer.x, source.y / buffer.y};
            uvBR = {(source.x + source.width) / buffer.x, (source.y + source.height) / buffer.y};
        }
    }

    auto& rd = ctx.m_data;
    if (uvTL == Vector2D{0, 0} && uvBR == Vector2D{1, 1}) {
        rd.primarySurfaceUVTopLeft     = {-1, -1};
        rd.primarySurfaceUVBottomRight = {-1, -1};
    } else {
        rd.primarySurfaceUVTopLeft     = uvTL;
        rd.primarySurfaceUVBottomRight = uvBR;
    }
}

// The main surface is already stretched to the window box; subsurfaces
// (video, embedded views) are drawn at their own size, so scale them too.
typedef CBox (*getTexBoxFn)(CSurfacePassElement*);
static CBox hkGetTexBox(CSurfacePassElement* self) {
    const CBox original = ((getTexBoxFn)g_hkTexBox->m_original)(self);

    const auto& d = self->m_data;
    if (d.mainSurface || d.popup || !d.surface || !d.pWindow || !d.pMonitor)
        return original;

    const auto scale = shrink(d.pWindow.get());
    if (!scale)
        return original;

    const auto mon  = d.pMonitor.lock();
    const auto size = d.surface->m_current.size;
    CBox       box{-mon->m_position.x + d.pos.x + d.localPos.x * scale->x, -mon->m_position.y + d.pos.y + d.localPos.y * scale->y,
                   std::max(size.x, 2.0) * scale->x, std::max(size.y, 2.0) * scale->y};

    if (d.squishOversized) {
        if (d.localPos.x * scale->x + box.width > d.w)
            box.width = d.w - d.localPos.x * scale->x;
        if (d.localPos.y * scale->y + box.height > d.h)
            box.height = d.h - d.localPos.y * scale->y;
    }
    return box;
}

// --- pointer ---------------------------------------------------------------

static Vector2D toFull(SP<CWLSurfaceResource> surface, const Vector2D& local) {
    const auto window = windowOf(surface);
    if (!window)
        return local;
    const auto scale = shrink(window.get());
    if (!scale)
        return local;
    return local / *scale;
}

// Report hover changes to the layout's Lua side as _G.omarchy_stage.hover().
// Deferred to the event loop: running Lua (which dispatches) from inside the
// seat manager isn't safe. Only the latest state is reported, so a fast sweep
// over several thumbnails costs one call.
static void reportHover(uintptr_t hovered) {
    if (hovered == g_hovered)
        return;
    g_hovered     = hovered;
    g_hoverReport = g_pEventLoopManager->doLaterLock([] {
        const auto addr = g_hovered ? std::format("0x{:x}", g_hovered) : std::string{};
        HyprlandAPI::invokeHyprctlCommand("eval", std::format("local s = _G.omarchy_stage; if s and s.hover then s.hover('{}') end", addr));
    });
}

typedef void (*setPointerFocusFn)(CSeatManager*, SP<CWLSurfaceResource>, const Vector2D&);
static void hkSetPointerFocus(CSeatManager* self, SP<CWLSurfaceResource> surface, const Vector2D& local) {
    ((setPointerFocusFn)g_hkFocus->m_original)(self, surface, toFull(surface, local));
    const auto window = windowOf(surface);
    reportHover(window && thumbSize(window.get()) ? reinterpret_cast<uintptr_t>(window.get()) : 0);
}

typedef void (*sendPointerMotionFn)(CSeatManager*, uint32_t, const Vector2D&);
static void hkSendPointerMotion(CSeatManager* self, uint32_t timeMs, const Vector2D& local) {
    ((sendPointerMotionFn)g_hkMotion->m_original)(self, timeMs, toFull(self->m_state.pointerFocus.lock(), local));
}

// Reaches a private member of Hyprland's the standard way: an explicit
// instantiation may name it.
template <typename Tag, typename Tag::type Member>
struct SPrivate {
    friend typename Tag::type privateMember(Tag) {
        return Member;
    }
};

// --- dragging --------------------------------------------------------------

// Hyprland floats a dragged tiled window for the drag and puts it back in the
// layout when it is dropped. In Layout Tile (dwindle), Layout Master and
// Layout Scroll its place stays in the layout meanwhile, as a placeholder
// that nothing is placed in, so the other windows don't move and the place
// shows the wallpaper. On the drop, going by the layout as it is shown and by
// the middle of the dragged window (dropPoint):
//   - Tile: the window splits the window under that point;
//   - Master: it swaps places with the window there, or takes the main spot
//     when that is empty;
//   - Scroll: it gets a column of its own beside the window there, on the
//     side of that one's middle the point is on.
// Dropped on its own place, or where there's no window, it goes back there.
using Layout::Tiled::CDwindleAlgorithm;
using Layout::Tiled::SDwindleNodeData;
using Layout::Tiled::CMasterAlgorithm;
using Layout::Tiled::SMasterNodeData;
using Layout::Tiled::CScrollingAlgorithm;
using Layout::Tiled::SScrollingTargetData;
using Layout::Tiled::SColumnData;
using Layout::Tiled::SScrollingData;

enum ePlaceholder : uint8_t {
    PLACEHOLDER_DWINDLE,
    PLACEHOLDER_MASTER,
    PLACEHOLDER_SCROLLING,
};

static CFunctionHook* g_hkDwRemove = nullptr;
static CFunctionHook* g_hkDwAdd    = nullptr;
static CFunctionHook* g_hkDwRecalc = nullptr;
static CFunctionHook* g_hkMaRemove = nullptr;
static CFunctionHook* g_hkMaMoved  = nullptr;
static CFunctionHook* g_hkMaCalc   = nullptr;
static CFunctionHook* g_hkMaAdd    = nullptr;
static CFunctionHook* g_hkMaResize = nullptr;
static CFunctionHook* g_hkMaNext   = nullptr;
static CFunctionHook* g_hkMaSize   = nullptr;
static CFunctionHook* g_hkScRemove = nullptr;
static CFunctionHook* g_hkScMoved  = nullptr;
static CFunctionHook* g_hkScRecalc = nullptr;
static CFunctionHook* g_hkSetPos   = nullptr;

static struct {
    ePlaceholder             kind = PLACEHOLDER_DWINDLE;
    Layout::ITiledAlgorithm* algo = nullptr;
    SP<Layout::ITarget>      target;
    WP<SDwindleNodeData>     dwindleNode;
    WP<SMasterNodeData>      masterNode;
    WP<SScrollingTargetData> scrollingData;
    PHLWORKSPACEREF          workspace;
} g_placeholder;

static CHyprSignalListener       g_closeListener;
static UP<SEventLoopDoLaterLock> g_placeholderCleanup;

// Master and Scroll place every window in one pass (and Scroll's pass also
// runs on its own, when the view scrolls); inside it the placeholder's window
// is left where the drag has it.
static int g_layoutPass = 0;

struct SLayoutPass {
    SLayoutPass() {
        ++g_layoutPass;
    }
    ~SLayoutPass() {
        --g_layoutPass;
    }
};

typedef void (*dwTargetFn)(CDwindleAlgorithm*, SP<Layout::ITarget>);
typedef void (*dwRecalcFn)(SDwindleNodeData*, bool, bool, bool);
typedef void (*maTargetFn)(CMasterAlgorithm*, SP<Layout::ITarget>);
typedef void (*maMovedFn)(CMasterAlgorithm*, SP<Layout::ITarget>, std::optional<Vector2D>);
typedef void (*maCalcFn)(CMasterAlgorithm*);
typedef void (*maAddFn)(CMasterAlgorithm*, SP<Layout::ITarget>, bool);
typedef void (*maResizeFn)(CMasterAlgorithm*, const Vector2D&, SP<Layout::ITarget>, Layout::eRectCorner);
typedef SP<Layout::ITarget> (*maNextFn)(CMasterAlgorithm*, SP<Layout::ITarget>);
typedef std::optional<Vector2D> (*maSizeFn)(CMasterAlgorithm*);
typedef void (*scTargetFn)(CScrollingAlgorithm*, SP<Layout::ITarget>);
typedef void (*scMovedFn)(CScrollingAlgorithm*, SP<Layout::ITarget>, std::optional<Vector2D>);
typedef void (*scRecalcFn)(SScrollingData*, bool);
typedef void (*setPosFn)(Layout::CWindowTarget*, const Layout::STargetBox&, uint8_t);

// The tiled algorithm the placeholder is in, if it's still that workspace's.
static Layout::ITiledAlgorithm* placeholderAlgo() {
    const auto ws = g_placeholder.workspace.lock();
    if (!g_placeholder.algo || !ws || !ws->space() || !ws->space()->algorithm() || !ws->space()->algorithm()->tiledAlgo())
        return nullptr;
    return ws->space()->algorithm()->tiledAlgo().get() == g_placeholder.algo ? g_placeholder.algo : nullptr;
}

// Is this target, being taken out of a tiled layout, the dragged window being
// floated for the drag? (toggleTargetFloating marks it wasTiling)
static bool floatedByDrag(const SP<Layout::ITarget>& target) {
    if (!target || g_placeholder.target || !target->wasTiling())
        return false;
    const auto window = target->window();
    return window && window == g_dragged.lock();
}

// A window's own target, not a group's: Master and Scroll leave only window
// targets in place.
static bool isWindowTarget(const SP<Layout::ITarget>& target) {
    const auto window = target ? target->window() : nullptr;
    return window && target.get() == static_cast<Layout::ITarget*>(window->windowTarget().get());
}

static void keepPlace(ePlaceholder kind, Layout::ITiledAlgorithm* algo, const SP<Layout::ITarget>& target) {
    g_placeholder           = {};
    g_placeholder.kind      = kind;
    g_placeholder.algo      = algo;
    g_placeholder.target    = target;
    g_placeholder.workspace = target->workspace();
}

static void maTakeOut(CMasterAlgorithm* self, const SP<Layout::ITarget>& target);

// Take the placeholder out of its layout, if there is one.
static void dropPlaceholder() {
    if (!g_placeholder.target)
        return;
    const auto algo = placeholderAlgo();
    const auto ph   = g_placeholder;
    g_placeholder   = {};
    if (!algo)
        return;
    switch (ph.kind) {
        case PLACEHOLDER_DWINDLE:
            if (const auto node = ph.dwindleNode.lock(); node && node->valid)
                ((dwTargetFn)g_hkDwRemove->m_original)(static_cast<CDwindleAlgorithm*>(algo), ph.target);
            break;
        case PLACEHOLDER_MASTER:
            if (const auto node = ph.masterNode.lock(); node && node->pTarget.lock() == ph.target)
                maTakeOut(static_cast<CMasterAlgorithm*>(algo), ph.target);
            break;
        case PLACEHOLDER_SCROLLING:
            if (const auto data = ph.scrollingData.lock(); data && data->column)
                ((scTargetFn)g_hkScRemove->m_original)(static_cast<CScrollingAlgorithm*>(algo), ph.target);
            break;
    }
}

// Master and Scroll: leave the placeholder's window alone in a layout pass.
static void hkSetPositionGlobal(Layout::CWindowTarget* self, const Layout::STargetBox& box, uint8_t flags) {
    if (g_layoutPass > 0 && g_placeholder.target && g_placeholder.kind != PLACEHOLDER_DWINDLE && static_cast<Layout::ITarget*>(self) == g_placeholder.target.get())
        return; // keep the place empty
    ((setPosFn)g_hkSetPos->m_original)(self, box, flags);
}

// Tile ----------------------------------------------------------------------

static void hkDwRemove(CDwindleAlgorithm* self, SP<Layout::ITarget> target) {
    if (floatedByDrag(target)) {
        if (const auto node = self->getNodeFromWindow(target->window())) {
            keepPlace(PLACEHOLDER_DWINDLE, self, target);
            g_placeholder.dwindleNode = node;
            return;
        }
    }
    if (target && target == g_placeholder.target && self == g_placeholder.algo) {
        dropPlaceholder();
        return;
    }
    ((dwTargetFn)g_hkDwRemove->m_original)(self, target);
}

static void hkDwRecalc(SDwindleNodeData* self, bool force, bool horizontal, bool vertical) {
    if (g_placeholder.target && g_placeholder.kind == PLACEHOLDER_DWINDLE && self == g_placeholder.dwindleNode.get())
        return; // keep the place empty
    ((dwRecalcFn)g_hkDwRecalc->m_original)(self, force, horizontal, vertical);
}

// Where a dragged tiled window is dropped: at its own middle, which is what
// you see over the other windows, wherever the pointer holds it. The pointer
// reaches the screen's edges and the middle may not (a wide window held near
// its right edge stops halfway), so in the pointer's last stretch before an
// edge the point goes over from the middle to the pointer. The stretch is a tenth
// of the screen, or what there was when the window was grabbed: grabbed at the
// top, the point starts out at the middle all the same.
static constexpr double        EDGE_STRETCH = 0.1;
static Vector2D                g_grabbedAt;
static std::optional<Vector2D> g_dropPoint; // while Hyprland ends the drag

static double dropAxis(double middle, double pointer, double grabbed, double from, double size) {
    const double to = from + size;
    const auto   stretch = [&](double room) { return room >= 0 ? std::min(room, size * EDGE_STRETCH) : size * EDGE_STRETCH; };
    const double before = stretch(grabbed - from), after = stretch(to - grabbed);
    double       at = middle;
    if (before >= 1 && pointer < from + before)
        at += (std::min(middle, pointer) - middle) * (from + before - pointer) / before;
    else if (after >= 1 && pointer > to - after)
        at += (std::max(middle, pointer) - middle) * (pointer - (to - after)) / after;
    return std::clamp(at, from, to - 1);
}

static Vector2D dropPoint(const PHLWINDOW& window) {
    const Vector2D mouse  = g_pInputManager->getMouseCoordsInternal();
    const auto     target = window && window->isFloating() ? window->layoutTarget() : nullptr;
    const auto     mon    = target && window->m_workspace ? window->m_workspace->m_monitor.lock() : nullptr;
    if (!mon)
        return mouse; // it never came loose
    const auto middle = target->position().middle();
    return {dropAxis(middle.x, mouse.x, g_grabbedAt.x, mon->m_position.x, mon->m_size.x),
            dropAxis(middle.y, mouse.y, g_grabbedAt.y, mon->m_position.y, mon->m_size.y)};
}

// How far a point is from a box; a drop between two windows goes to the
// nearer one, within DROP_GAP.
static constexpr double DROP_GAP = 100; // the dock's room and a gap
static double           away(const CBox& box, const Vector2D& p) {
    return std::hypot(std::max({box.x - p.x, 0.0, p.x - (box.x + box.w)}), std::max({box.y - p.y, 0.0, p.y - (box.y + box.h)}));
}

struct SPointerPos {
    using type = Vector2D Pointer::CPointerManager::*;
    friend type privateMember(SPointerPos);
};
template struct SPrivate<SPointerPos, &Pointer::CPointerManager::m_pointerPos>;

// Hyprland's layouts, and the hooks here, ask where the pointer is to place a
// dropped window: while one does, that is the drop point.
struct SPointerAtDrop {
    std::optional<Vector2D> real;
    SPointerAtDrop(const SP<Layout::ITarget>& target) {
        const auto window = target ? target->window() : nullptr;
        if (!g_dropPoint || !window || window != g_dragged.lock())
            return;
        real = pos();
        pos() = *g_dropPoint;
    }
    ~SPointerAtDrop() {
        if (real)
            pos() = *real;
    }
    // onto the window it goes to, from the gap beside it
    void into(const CBox& box) {
        if (real && box.w > 2 && box.h > 2)
            pos() = {std::clamp(pos().x, box.x + 1, box.x + box.w - 1), std::clamp(pos().y, box.y + 1, box.y + box.h - 1)};
    }
    static Vector2D& pos() {
        return (*Pointer::mgr()).*privateMember(SPointerPos{});
    }
};

// The window a drop at this point splits, or none: back to its own place.
static PHLWINDOW splitUnder(const SP<SDwindleNodeData>& own, const PHLWINDOW& window, const PHLWORKSPACE& ws, const Vector2D& point) {
    PHLWINDOW under;
    double    nearest = std::min(DROP_GAP, away(own->box, point));
    for (const auto& w : Desktop::viewState()->windows()) {
        if (w && w != window && w->mapped() && !w->isFloating() && w->m_workspace == ws && away(w->layoutBox(), point) < nearest) {
            under   = w;
            nearest = away(w->layoutBox(), point);
        }
    }
    return under;
}

static void hkDwAdd(CDwindleAlgorithm* self, SP<Layout::ITarget> target) {
    SPointerAtDrop at(target);
    if (!target || target != g_placeholder.target) {
        ((dwTargetFn)g_hkDwAdd->m_original)(self, target);
        return;
    }

    const auto node = g_placeholder.kind == PLACEHOLDER_DWINDLE ? g_placeholder.dwindleNode.lock() : nullptr;
    if (self != placeholderAlgo() || !node) {
        // dropped on another workspace
        dropPlaceholder();
        ((dwTargetFn)g_hkDwAdd->m_original)(self, target);
        return;
    }

    const auto window = target->window();
    const auto ws     = target->workspace();
    const auto mouse  = g_pInputManager->getMouseCoordsInternal();
    const auto under  = splitUnder(node, window, ws, mouse);

    if (!under) {
        // back to its own place
        g_placeholder = {};
        self->recalculate();
        return;
    }

    // Split the window under the pointer. Dwindle looks for it by the layout
    // boxes, where the dragged window is still under the pointer: give it its
    // old place first so it isn't found instead.
    at.into(under->layoutBox());
    g_placeholder = {};
    target->setPositionGlobal({node->box, node->box}, Layout::TARGET_UPDATE_NO_CLIENT_CONFIGURE);
    ((dwTargetFn)g_hkDwAdd->m_original)(self, target);
    // The placeholder comes before the new node, so it's the one removed.
    if (node->valid && node->pTarget.lock() == target)
        ((dwTargetFn)g_hkDwRemove->m_original)(self, target);
}

// Master --------------------------------------------------------------------

// The main spot stays empty once the main window leaves it (closed,
// minimized, let loose, moved away), as Stage's middle does: Hyprland would
// put the first window of the stack there. The stack stays where it is until
// a window comes to the workspace, or one of the stack is taken there (the
// window button, a drag, SUPER + SHIFT + arrow).
//
// Empty is a layout with windows and no master, which Hyprland itself never
// has. For a layout pass a master with no window stands in, so Hyprland works
// out the stack's places as with a main window. The width the main window had
// is kept in every node's percMaster meanwhile.
struct SMasterNodes {
    using type = std::vector<SP<SMasterNodeData>> CMasterAlgorithm::*;
    friend type privateMember(SMasterNodes);
};
template struct SPrivate<SMasterNodes, &CMasterAlgorithm::m_masterNodesData>;

static std::vector<SP<SMasterNodeData>>& masterNodes(CMasterAlgorithm* self) {
    return self->*privateMember(SMasterNodes{});
}

class CNoWindowTarget : public Layout::ITarget {
  public:
    CNoWindowTarget() = default;
    Layout::eTargetType type() override {
        return Layout::TARGET_TYPE_WINDOW;
    }
    void setPositionGlobal(const Layout::STargetBox&, uint8_t) override {}
    PHLWINDOW window() const override {
        return nullptr;
    }
    bool floating() override {
        return false;
    }
    void setFloating(bool) override {}
    std::expected<Layout::SGeometryRequested, Layout::eGeometryFailure> desiredGeometry() override {
        return std::unexpected(Layout::GEOMETRY_NO_DESIRED);
    }
    std::optional<Vector2D> minSize() override {
        return std::nullopt;
    }
    std::optional<Vector2D> maxSize() override {
        return std::nullopt;
    }
    void damageEntire() override {}
    void warpPositionSize() override {}
    void onUpdateSpace() override {}
};

static SP<Layout::ITarget>                         g_noWindow;
static bool                                        g_keepMainEmpty = false; // the hooks it takes are all in
static std::unordered_map<CMasterAlgorithm*, CBox> g_emptyMain;             // where the empty spot is, by the last pass
// For Lua: the last window taken out of a Master layout, and whether it was
// the main one; the last one that came in with no main window there.
static uintptr_t                                   g_masterLeft        = 0;
static bool                                        g_masterLeftWasMain = false;
static uintptr_t                                   g_masterFilled      = 0;

static uintptr_t windowAddress(const SP<Layout::ITarget>& target) {
    const auto window = target ? target->window() : nullptr;
    return reinterpret_cast<uintptr_t>(window.get());
}

static bool mainIsEmpty(CMasterAlgorithm* self) {
    const auto& nodes = masterNodes(self);
    return g_keepMainEmpty && !nodes.empty() && std::ranges::none_of(nodes, [](const auto& n) { return n->isMaster; });
}

static void setMainShare(CMasterAlgorithm* self, float share) {
    for (const auto& n : masterNodes(self))
        n->percMaster = share;
}

struct SEmptyMain {
    CMasterAlgorithm*   self = nullptr;
    SP<SMasterNodeData> node;

    SEmptyMain(CMasterAlgorithm* algo) : self(algo) {
        if (!mainIsEmpty(self))
            return;
        auto& nodes      = masterNodes(self);
        node             = makeShared<SMasterNodeData>();
        node->isMaster   = true;
        node->percMaster = nodes.front()->percMaster;
        node->pTarget    = g_noWindow;
        nodes.insert(nodes.begin(), node);
    }
    ~SEmptyMain() {
        if (!node)
            return;
        std::erase(masterNodes(self), node);
        setMainShare(self, node->percMaster);
        g_emptyMain[self] = CBox{node->position, node->size};
    }
};

static bool inEmptyMain(CMasterAlgorithm* self, const Vector2D& point) {
    const auto it = g_emptyMain.find(self);
    return mainIsEmpty(self) && it != g_emptyMain.end() && it->second.containsPoint(point);
}

static void hkMaCalculate(CMasterAlgorithm* self);
static CMasterAlgorithm* masterOf(const PHLWORKSPACE& ws);

// The window of the layout used last, other than this one.
static PHLWINDOW lastUsed(CMasterAlgorithm* self, const PHLWINDOW& except) {
    for (const auto& ref : Desktop::History::windowTracker()->fullHistory() | std::views::reverse) {
        const auto w      = ref.lock();
        const auto target = w && w != except && Desktop::View::validMapped(w) ? w->layoutTarget() : nullptr;
        if (target && self->getNodeFromTarget(target))
            return w;
    }
    return nullptr;
}

// The focused main window minimized or sent to another workspace: Hyprland
// focuses the window behind it, and with none there the oldest one. It goes to
// the one used last instead, as when the main window closes.
static UP<SEventLoopDoLaterLock> g_masterFocus;

static void focusLastUsed(CMasterAlgorithm* self, const PHLWINDOW& leaving) {
    const auto next = lastUsed(self, leaving);
    if (!next || !leaving || leaving != Desktop::focusState()->window())
        return;
    g_masterFocus = g_pEventLoopManager->doLaterLock([left = PHLWINDOWREF{leaving}, ref = PHLWINDOWREF{next}] {
        const auto next    = ref.lock();
        const auto leaving = left.lock();
        const auto now     = Desktop::focusState()->window();
        if (next && leaving && now && now != next && now != leaving && Desktop::View::validMapped(next) && !now->isFloating() &&
            next->m_workspace == now->m_workspace && leaving->m_workspace != now->m_workspace)
            Desktop::focusState()->fullWindowFocus(next, Desktop::FOCUS_REASON_KEYBIND);
    });
}

// Out of the layout; the main window leaves its spot empty.
static void maTakeOut(CMasterAlgorithm* self, const SP<Layout::ITarget>& target) {
    auto&      nodes = masterNodes(self);
    const auto node  = self->getNodeFromTarget(target);
    if (node) {
        g_masterLeft        = windowAddress(target);
        g_masterLeftWasMain = node->isMaster;
    }
    const bool otherMain = std::ranges::any_of(nodes, [&](const auto& n) { return n->isMaster && n != node; });
    if (!g_keepMainEmpty || !node || nodes.size() < 2 || otherMain) {
        ((maTargetFn)g_hkMaRemove->m_original)(self, target);
        return;
    }
    // As Hyprland does it, but for the new main window.
    if (const auto window = target->window(); window && Fullscreen::controller()->isFullscreen(window))
        Fullscreen::controller()->setFullscreenMode(window, Fullscreen::FSMODE_NONE);
    const float share = node->isMaster ? node->percMaster : nodes.front()->percMaster;
    if (node->isMaster)
        focusLastUsed(self, target->window());
    std::erase(nodes, node);
    setMainShare(self, share);
    hkMaCalculate(self);
}

// The main window's width set by hand (a drag, the resize keys), workspace ->
// share of the room. Hyprland keeps it in the windows' nodes, so it is gone
// with the last of them, and on each config reload, which makes the layouts
// anew. Lua keeps it on disk (hypr/master.lua) and hands it back.
static std::unordered_map<int64_t, float> g_mainShare;
static int64_t                            g_shareSet = 0; // the workspace whose width a drag is changing
static UP<SEventLoopDoLaterLock>          g_shareReport;
static bool                               g_masterWaits = false; // a layout pass would come too soon

static int64_t workspaceNumber(const PHLWORKSPACE& ws) {
    return ws ? static_cast<int64_t>(ws->numberedID().value_or(0)) : 0;
}

static float mainShare(CMasterAlgorithm* self) {
    const auto& nodes = masterNodes(self);
    for (const auto& n : nodes) {
        if (n->isMaster)
            return n->percMaster;
    }
    return nodes.empty() ? 0.F : nodes.front()->percMaster;
}

static void reportShare() {
    if (g_shareSet <= 0)
        return;
    g_shareReport = g_pEventLoopManager->doLaterLock([id = g_shareSet] {
        const auto it = g_mainShare.find(id);
        if (it == g_mainShare.end())
            return;
        HyprlandAPI::invokeHyprctlCommand(
            "eval", std::format("local b = _G.better_layouts; if b and b.master and b.master.keep_share then b.master.keep_share({}, {:.5f}) end", id, it->second));
    });
    g_shareSet = 0;
}

// A window that comes in takes the empty spot, at the width it had. Dropped
// there by a drag, only if it was let go over it. The first window of a
// workspace gets the width set there by hand.
static void hkMaAdd(CMasterAlgorithm* self, SP<Layout::ITarget> target, bool firstMap) {
    SPointerAtDrop at(target);
    const auto& nodes   = masterNodes(self);
    const bool  first   = nodes.empty();
    const bool  noMain  = std::ranges::none_of(nodes, [](const auto& n) { return n->isMaster; });
    const bool  empty   = mainIsEmpty(self);
    const auto  window  = target ? target->window() : nullptr;
    const auto  kept    = first && target ? g_mainShare.find(workspaceNumber(target->workspace())) : g_mainShare.end();
    const float share   = empty ? nodes.front()->percMaster : kept != g_mainShare.end() ? kept->second : 0.F;
    const bool  dragged = !firstMap && window && window == g_dragged.lock();
    const bool  onSpot  = !dragged || first || inEmptyMain(self, g_pInputManager->getMouseCoordsInternal());
    if (windowAddress(target) == g_masterLeft)
        g_masterLeft = 0;

    // One pass, once the window is where it goes: its app is told one size.
    g_masterWaits = share > 0;
    ((maAddFn)g_hkMaAdd->m_original)(self, target, firstMap);
    g_masterWaits = false;

    const auto node = self->getNodeFromTarget(target); // none: too big to tile, Hyprland let it float
    if (node)
        g_masterFilled = noMain && onSpot ? windowAddress(target) : 0;
    if (share <= 0)
        return;
    if (node) {
        node->isMaster = onSpot;
        setMainShare(self, share);
    }
    hkMaCalculate(self);
}

static void hkMaResize(CMasterAlgorithm* self, const Vector2D& delta, SP<Layout::ITarget> target, Layout::eRectCorner corner) {
    const float before = mainShare(self);
    {
        SEmptyMain empty(self);
        ((maResizeFn)g_hkMaResize->m_original)(self, delta, target, corner);
    }
    const float share = mainShare(self);
    const auto  id    = target ? workspaceNumber(target->workspace()) : 0;
    if (id <= 0 || share == before)
        return;
    g_mainShare[id] = share;
    g_shareSet      = id;
    // A drag is kept once it ends (g_dragEndedListener).
    if (!g_layoutManager->dragController()->target())
        reportShare();
}

// The main window closed: the focus goes to the window of the stack used last.
static SP<Layout::ITarget> hkMaNext(CMasterAlgorithm* self, SP<Layout::ITarget> old) {
    const auto node = self->getNodeFromTarget(old);
    if (mainIsEmpty(self) || (g_keepMainEmpty && node && node->isMaster)) {
        if (const auto next = lastUsed(self, old ? old->window() : nullptr))
            return next->layoutTarget();
    }
    return ((maNextFn)g_hkMaNext->m_original)(self, old);
}

static std::optional<Vector2D> hkMaSize(CMasterAlgorithm* self) {
    if (const auto it = g_emptyMain.find(self); it != g_emptyMain.end() && mainIsEmpty(self))
        return it->second.size();
    return ((maSizeFn)g_hkMaSize->m_original)(self);
}

static CMasterAlgorithm* masterOf(const PHLWORKSPACE& ws) {
    if (!ws || !ws->space() || !ws->space()->algorithm() || !ws->space()->algorithm()->tiledAlgo())
        return nullptr;
    return dynamic_cast<CMasterAlgorithm*>(ws->space()->algorithm()->tiledAlgo().get());
}

// The plugin goes: Hyprland can't lay out a Master with no main window.
static void fillEmptyMains() {
    if (!g_keepMainEmpty)
        return;
    for (const auto& w : Desktop::viewState()->windows()) {
        const auto algo = w ? masterOf(w->m_workspace) : nullptr;
        if (!algo || !mainIsEmpty(algo))
            continue;
        masterNodes(algo).front()->isMaster = true;
        algo->recalculate();
    }
    g_keepMainEmpty = false;
}

static void hkMaRemove(CMasterAlgorithm* self, SP<Layout::ITarget> target) {
    if (floatedByDrag(target) && isWindowTarget(target)) {
        if (const auto node = self->getNodeFromTarget(target)) {
            keepPlace(PLACEHOLDER_MASTER, self, target);
            g_placeholder.masterNode = node;
            return;
        }
    }
    if (target && target == g_placeholder.target && self == g_placeholder.algo) {
        dropPlaceholder();
        return;
    }
    maTakeOut(self, target);
}

static void hkMaCalculate(CMasterAlgorithm* self) {
    if (g_masterWaits)
        return;
    SLayoutPass pass;
    SEmptyMain  empty(self);
    ((maCalcFn)g_hkMaCalc->m_original)(self);
}

// The window a drop at this point swaps places with, or none.
static SP<Layout::ITarget> swapUnder(CMasterAlgorithm* self, const SP<SMasterNodeData>& own, const SP<Layout::ITarget>& target, const Vector2D& point) {
    const auto          window  = target->window();
    const auto          ws      = target->workspace();
    double              nearest = std::min(DROP_GAP, away(CBox{own->position, own->size}, point));
    SP<Layout::ITarget> under;
    for (const auto& w : Desktop::viewState()->windows()) {
        if (!w || w == window || !w->mapped() || w->isFloating() || w->m_workspace != ws)
            continue;
        const auto other = w->layoutTarget();
        const auto n     = other ? self->getNodeFromTarget(other) : nullptr;
        if (n && n != own && away(CBox{n->position, n->size}, point) < nearest) {
            under   = other;
            nearest = away(CBox{n->position, n->size}, point);
        }
    }
    return under;
}

static void hkMaMoved(CMasterAlgorithm* self, SP<Layout::ITarget> target, std::optional<Vector2D> focalPoint) {
    SPointerAtDrop at(target);
    if (!target || target != g_placeholder.target) {
        ((maMovedFn)g_hkMaMoved->m_original)(self, target, focalPoint);
        return;
    }

    const auto node = g_placeholder.kind == PLACEHOLDER_MASTER ? g_placeholder.masterNode.lock() : nullptr;
    if (self != placeholderAlgo() || !node || node->pTarget.lock() != target) {
        // dropped on another workspace
        dropPlaceholder();
        ((maMovedFn)g_hkMaMoved->m_original)(self, target, focalPoint);
        return;
    }

    // Its node is still in the layout: swap it with the window under the
    // drop point, put it on the empty main spot, or leave it where it is.
    g_placeholder    = {};
    const auto mouse = g_pInputManager->getMouseCoordsInternal();
    if (inEmptyMain(self, mouse))
        node->isMaster = true;
    else if (const auto under = swapUnder(self, node, target, mouse))
        self->swapTargets(target, under);
    self->recalculate();
}

// Scroll --------------------------------------------------------------------

static void hkScRemove(CScrollingAlgorithm* self, SP<Layout::ITarget> target) {
    if (floatedByDrag(target) && isWindowTarget(target)) {
        if (const auto data = self->dataFor(target); data && data->column) {
            keepPlace(PLACEHOLDER_SCROLLING, self, target);
            g_placeholder.scrollingData = data;
            return;
        }
    }
    if (target && target == g_placeholder.target && self == g_placeholder.algo) {
        dropPlaceholder();
        return;
    }
    ((scTargetFn)g_hkScRemove->m_original)(self, target);
}

static void hkScRecalculate(SScrollingData* self, bool forceInstant) {
    SLayoutPass pass;
    ((scRecalcFn)g_hkScRecalc->m_original)(self, forceInstant);
}

// One window a column: one that Hyprland put in another's column (a window
// dragged here from another workspace) gets a column of its own beside it, on
// the side of it the pointer is on.
static void ownColumn(CScrollingAlgorithm* self, const SP<Layout::ITarget>& target) {
    const auto data   = target ? self->dataFor(target) : nullptr;
    const auto column = data ? data->column.lock() : nullptr;
    const auto sd     = column ? column->scrollingData.lock() : nullptr;
    if (!sd || column->targetDatas.size() < 2)
        return;
    const auto columnIdx = sd->idx(column);
    if (columnIdx < 0)
        return;
    const auto mouse  = g_pInputManager->getMouseCoordsInternal();
    const auto middle = data->layoutBox.middle();
    const bool before = sd->controller->isPrimaryHorizontal() ? mouse.x < middle.x : mouse.y < middle.y;
    column->remove(target);
    const auto into = sd->add(static_cast<int>(columnIdx) - (before ? 1 : 0));
    into->add(target);
    sd->fitCol(into);
    sd->recalculate();
}

// The window a drop at this point goes beside, or none.
static SP<SScrollingTargetData> besideUnder(const SP<SScrollingData>& sd, const SP<SScrollingTargetData>& own, const Vector2D& point) {
    SP<SScrollingTargetData> under;
    double                   nearest = std::min(DROP_GAP, away(own->layoutBox, point));
    for (const auto& col : sd->columns) {
        for (const auto& td : col->targetDatas) {
            if (td && td != own && td->target && away(td->layoutBox, point) < nearest) {
                under   = td;
                nearest = away(td->layoutBox, point);
            }
        }
    }
    return under;
}

// On which side of it: before it, or after.
static bool goesBefore(const SP<SScrollingData>& sd, const CBox& box, const Vector2D& point) {
    return sd->controller->isPrimaryHorizontal() ? point.x < box.middle().x : point.y < box.middle().y;
}

static void hkScMoved(CScrollingAlgorithm* self, SP<Layout::ITarget> target, std::optional<Vector2D> focalPoint) {
    SPointerAtDrop at(target);
    if (!target || target != g_placeholder.target) {
        ((scMovedFn)g_hkScMoved->m_original)(self, target, focalPoint);
        ownColumn(self, target);
        return;
    }

    const auto data   = g_placeholder.kind == PLACEHOLDER_SCROLLING ? g_placeholder.scrollingData.lock() : nullptr;
    const auto column = data ? data->column.lock() : nullptr;
    const auto sd     = column ? column->scrollingData.lock() : nullptr;
    if (self != placeholderAlgo() || !sd || data->target.lock() != target) {
        // dropped on another workspace
        dropPlaceholder();
        ((scMovedFn)g_hkScMoved->m_original)(self, target, focalPoint);
        ownColumn(self, target);
        return;
    }
    g_placeholder = {};

    // The window under the drop point, by the places the layout shows.
    const auto mouse       = g_pInputManager->getMouseCoordsInternal();
    const auto under       = besideUnder(sd, data, mouse);
    const auto underColumn = under ? under->column.lock() : nullptr;
    const auto underTarget = under ? under->target.lock() : nullptr;
    if (!underColumn || !underTarget) {
        // back to its own place
        sd->recalculate();
        return;
    }

    const bool before = goesBefore(sd, under->layoutBox, mouse);
    // The width set by hand goes with the window, not a shared column's.
    const std::optional<float> width = column->targetDatas.size() == 1 ? std::optional<float>(column->getColumnWidth()) : std::nullopt;

    // Out of its old place, as Hyprland takes it out when a drag begins (this
    // lays the others out again), then in at the new one, as it puts it back.
    ((scTargetFn)g_hkScRemove->m_original)(self, target);

    // In a column of its own, beside the one it was dropped on: on the side
    // of that one's middle the drop point is on. A column holds one window.
    const auto columnIdx = sd->idx(underColumn);
    const auto into      = columnIdx < 0 ? sd->add(width) : sd->add(static_cast<int>(columnIdx) - (before ? 1 : 0), width);
    into->add(target);
    sd->fitCol(into);
    sd->recalculate();
}

// Where the window would land ------------------------------------------------

// While a tiled window is dragged, the place it would take if let go now is
// marked: outlined in the active border's colour and lightly filled, over the
// windows, as the dragged one covers most of it. The same functions decide it
// as decide the drop above; for Stage, whose drop is Lua's (stage.lua, M.drop),
// the zones it sent as the drag began. Over another workspace nothing is
// marked, as its layout decides there.
static std::optional<CBox>       g_marked;
static CBox                      g_ownPlace; // the dragged window's, as it was drawn
static UP<SEventLoopDoLaterLock> g_markLater;
static UP<SEventLoopDoLaterLock> g_zonesAsked;
static CHyprSignalListener       g_dragMovedListener;
static CHyprSignalListener       g_renderListener;
static constexpr int             MARK_BORDER  = 3;
static constexpr double          SCROLL_STRIP = 90;
static PHLWORKSPACEREF           g_dragWorkspace;

static struct {
    uintptr_t         window  = 0;
    double            columnX = 0, columnW = 0;
    CBox              middle; // empty: the dragged window is the middle one
    std::vector<CBox> thumbs;
} g_zones;

static CBox drawnBox(const PHLWINDOW& window) {
    return window->geometricBox(Desktop::View::IGeometric::GEOMETRIC_GOAL);
}

static CBox stagePlace(const Vector2D& p) {
    if (g_ownPlace.containsPoint(p))
        return g_ownPlace;
    if (p.x >= g_zones.columnX && p.x < g_zones.columnX + g_zones.columnW)
        return g_zones.middle.w > 0 ? g_zones.middle : g_ownPlace;
    const bool left = p.x < g_zones.columnX;
    CBox       best = g_ownPlace;
    double     from = -1;
    bool       any  = false;
    for (const auto& t : g_zones.thumbs) {
        if ((t.middle().x < g_zones.columnX) != left)
            continue;
        const double d = t.containsPoint(p) ? -1 : t.middle().distance(p);
        if (!any || d < from) {
            best = t;
            from = d;
            any  = true;
        }
    }
    return best;
}

static std::optional<CBox> landingPlace() {
    const auto window = g_dragged.lock();
    if (!window || !window->isFloating() || !g_layoutManager->dragController()->target())
        return std::nullopt;
    Vector2D point = dropPoint(window);
    if (g_draggedOnStage) {
        if (g_zones.window != reinterpret_cast<uintptr_t>(window.get()) || window->m_workspace != g_dragWorkspace.lock())
            return std::nullopt;
        return stagePlace(point);
    }
    const auto algo = placeholderAlgo();
    if (!algo || !g_placeholder.target || g_placeholder.target->window() != window || window->m_workspace != g_placeholder.workspace.lock())
        return std::nullopt;
    switch (g_placeholder.kind) {
        case PLACEHOLDER_DWINDLE: {
            const auto node  = g_placeholder.dwindleNode.lock();
            const auto under = node ? splitUnder(node, window, window->m_workspace, point) : nullptr;
            if (!under)
                return g_ownPlace;
            // The half it will have, as Dwindle splits: side by side when it's
            // wider than high, on the side of its middle the point is on.
            static const auto SMART = CConfigValue<Config::INTEGER>("dwindle:smart_split");
            static const auto RATIO = CConfigValue<Config::FLOAT>("dwindle:split_width_multiplier");
            const CBox        box   = under->layoutBox();
            CBox              half  = drawnBox(under);
            if (*SMART)
                return half;
            if (box.w > box.h * *RATIO) {
                half.w /= 2;
                if (point.x >= box.middle().x)
                    half.x += half.w;
            } else {
                half.h /= 2;
                if (point.y >= box.middle().y)
                    half.y += half.h;
            }
            return half;
        }
        case PLACEHOLDER_MASTER: {
            const auto self = static_cast<CMasterAlgorithm*>(algo);
            const auto node = g_placeholder.masterNode.lock();
            if (!node)
                return std::nullopt;
            if (inEmptyMain(self, point))
                return g_emptyMain.at(self);
            const auto under = swapUnder(self, node, g_placeholder.target, point);
            return under && under->window() ? drawnBox(under->window()) : g_ownPlace;
        }
        case PLACEHOLDER_SCROLLING: {
            const auto data   = g_placeholder.scrollingData.lock();
            const auto column = data ? data->column.lock() : nullptr;
            const auto sd     = column ? column->scrollingData.lock() : nullptr;
            if (!sd)
                return std::nullopt;
            const auto under  = besideUnder(sd, data, point);
            const auto beside = under ? under->column.lock() : nullptr;
            const auto target = under ? under->target.lock() : nullptr;
            if (!beside || !target || !target->window())
                return g_ownPlace;
            // Between two columns: a strip at the edge of the one it goes
            // beside. Next to its own place it stays there.
            const bool before = goesBefore(sd, under->layoutBox, point);
            if (sd->idx(beside) == sd->idx(column) + (before ? 1 : -1))
                return g_ownPlace;
            CBox strip = drawnBox(target->window());
            if (sd->controller->isPrimaryHorizontal()) {
                const double w = std::min(strip.w / 2, SCROLL_STRIP);
                if (!before)
                    strip.x += strip.w - w;
                strip.w = w;
            } else {
                const double h = std::min(strip.h / 2, SCROLL_STRIP);
                if (!before)
                    strip.y += strip.h - h;
                strip.h = h;
            }
            return strip;
        }
    }
    return std::nullopt;
}

static void damageMark() {
    if (g_marked)
        g_pHyprRenderer->damageBox(g_marked->copy().expand(MARK_BORDER + 2));
}

static void unmarkTarget() {
    g_markLater.reset();
    damageMark();
    g_marked.reset();
}

static void markTarget() {
    const auto place = landingPlace();
    if (place == g_marked)
        return;
    damageMark();
    g_marked = place;
    damageMark();
}

static void drawMark(Render::CRenderContext& ctx, const PHLMONITOR& mon) {
    const auto window = g_dragged.lock();
    if (!mon || !window || !window->m_workspace || window->m_workspace->m_monitor.lock() != mon)
        return;
    static const auto COLOR    = CConfigValue<Config::IComplexConfigValue>("general:col.active_border");
    static const auto ROUNDING = CConfigValue<Config::INTEGER>("decoration:rounding");
    const auto*       grad     = dynamic_cast<Config::CGradientValueData*>(COLOR.ptr());
    if (!grad || grad->m_colors.empty())
        return;
    CBox box = g_marked->copy().translate(-mon->m_position).scale(mon->m_scale).round();
    const int round = static_cast<int>(std::round(*ROUNDING * mon->m_scale));

    CRectPassElement::SRectData fill;
    fill.box     = box;
    fill.color   = grad->m_colors.front();
    fill.color.a = 0.18;
    fill.round   = round;
    ctx.m_pass.add(makeUnique<CRectPassElement>(fill));

    CBorderPassElement::SBorderData line;
    line.box        = box;
    line.grad1      = *grad;
    line.round      = round;
    line.borderSize = MARK_BORDER;
    ctx.m_pass.add(makeUnique<CBorderPassElement>(line));
}

// Stage, the Lua layout: with binds:drag_threshold 0 (the default) Hyprland
// floats the dragged window right in beginDragTarget, and the layout lays out
// again at once, so the window being dragged is recorded before that (the
// placeholders above need it too): the layout asks for it with
// hl.plugin.stagethumbs.dragging() and keeps its slot empty. After the drop
// the layout gets _G.omarchy_stage.drop(address, x, y), with the drop point
// (dropPoint), deferred to the event loop as for hover.
static bool onStage(const PHLWINDOW& window) {
    if (!window || window->isFloating())
        return false;
    const auto& ws = window->m_workspace;
    if (!ws)
        return false;
    const auto space = ws->space();
    if (!space || !space->algorithm() || !space->algorithm()->tiledAlgo())
        return false;
    return Layout::Supplementary::algoMatcher()->getNameForTiledAlgo(space->algorithm()->tiledAlgo().get()) == LAYOUT;
}

// As the tag dispatcher does it: the window rules that match tags run again.
static void setDragTag(const PHLWINDOW& window, bool on) {
    if (!window || !window->m_ruleApplicator)
        return;
    if (window->m_ruleApplicator->m_tagKeeper.applyTag((on ? "+" : "-") + DRAG_TAG))
        window->m_ruleApplicator->propertiesChanged(Desktop::Rule::RULE_PROP_TAG);
}

// The drag is over: the tag comes off, and a window still floating (not put
// back in a layout) is told the size it now has.
static void clearDragTag() {
    const auto window   = g_dragTagged.lock();
    const bool keptSize = g_dragFull.has_value();
    g_dragFull.reset();
    g_dragTagged.reset();
    if (!window)
        return;
    setDragTag(window, false);
    if (keptSize && window->isFloating() && window->windowTarget()) {
        window->windowTarget()->sendWindowSize(true);
        g_pHyprRenderer->damageWindow(window);
    }
}

// Where a dragged window started, kept privately by Hyprland's drag
// controller: each motion puts the window there plus the pointer's travel.
// Reached
// (SPrivate) so the grab point can be kept (below).
struct SBeginDragPosition {
    using type = Vector2D Layout::Supplementary::CDragStateController::*;
    friend type privateMember(SBeginDragPosition);
};
template struct SPrivate<SBeginDragPosition, &Layout::Supplementary::CDragStateController::m_beginDragPositionXY>;
struct SBeginDragXY {
    using type = Vector2D Layout::Supplementary::CDragStateController::*;
    friend type privateMember(SBeginDragXY);
};
template struct SPrivate<SBeginDragXY, &Layout::Supplementary::CDragStateController::m_beginDragXY>;
// the point of the window the pointer holds: each motion puts the window at
// the pointer minus this (centred by Hyprland with binds:drag_center_window)
struct SDragHotspot {
    using type = Vector2D Layout::Supplementary::CDragStateController::*;
    friend type privateMember(SDragHotspot);
};
template struct SPrivate<SDragHotspot, &Layout::Supplementary::CDragStateController::m_dragHotspot>;

// Hyprland centres a tiled window on the pointer as it comes loose for a
// drag (binds:drag_center_window, on by default). The spot a tiled window was grabbed at, relative to its box (0 to 1 each
// way), until it comes loose: Hyprland floats it right away for SUPER + drag,
// or at the first motion (updateDragWindow) for a drag begun otherwise, such
// as the window button's.
static std::optional<Vector2D> g_grabRel;
static WP<Layout::ITarget>     g_grabTarget;
static CFunctionHook*          g_hkUpdateDrag = nullptr;

// The window just come loose goes where the pointer keeps its grabbed spot,
// and the drag carries on from there.
static void keepGrab(const SP<Layout::ITarget>& target) {
    if (!g_grabRel || !target)
        return;
    const auto  window = target->window();
    const auto& dc     = g_layoutManager->dragController();
    if (!window || !window->isFloating() || !dc || dc->target() != target)
        return;
    const Vector2D mouse = g_pInputManager->getMouseCoordsInternal();
    const CBox     now   = target->position();
    const auto     pos   = Vector2D{mouse.x - g_grabRel->x * now.w, mouse.y - g_grabRel->y * now.h};
    target->setPositionGlobal(CBox{pos, now.size()});
    (*dc).*privateMember(SBeginDragPosition{}) = pos;
    (*dc).*privateMember(SBeginDragXY{})       = mouse;
    (*dc).*privateMember(SDragHotspot{})       = mouse - pos;
    g_grabRel.reset();
}

typedef bool (*updateDragFn)(Layout::Supplementary::CDragStateController*);
static bool hkUpdateDrag(Layout::Supplementary::CDragStateController* self) {
    const auto result = ((updateDragFn)g_hkUpdateDrag->m_original)(self);
    if (g_grabRel) {
        const auto target = g_grabTarget.lock();
        if (target && self->target() == target)
            keepGrab(target);
    }
    return result;
}

typedef void (*beginDragFn)(Layout::CLayoutManager*, SP<Layout::ITarget>, eMouseBindMode, std::optional<Layout::eRectCorner>, bool);
static void hkBeginDrag(Layout::CLayoutManager* self, SP<Layout::ITarget> target, eMouseBindMode mode, std::optional<Layout::eRectCorner> edge, bool exclusive) {
    const auto window = target ? target->window() : nullptr;
    g_dragged.reset();
    g_draggedOnStage = false;
    g_resized.reset();
    dropPlaceholder();
    clearDragTag();
    if (mode == MBIND_MOVE && window && !window->isFloating()) {
        g_dragged        = window;
        g_draggedOnStage = onStage(window);
        // before Hyprland floats it, so its title bar never shows, and so it
        // keeps the size its app has now (a thumbnail's full size in Stage)
        const auto thumb = thumbSize(window.get());
        const auto size  = thumb ? *thumb : window->size(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        if (size.x >= 1 && size.y >= 1)
            g_dragFull = size;
        setDragTag(window, true);
        g_dragTagged = window;
    } else if (mode >= MBIND_RESIZE && onStage(window)) {
        g_resized     = window;
        g_resizeGrabX = g_pInputManager->getMouseCoordsInternal().x;
        g_resizeDx    = 0;
    }
    // A tiled window dragged comes loose at another size, centred on the
    // pointer by Hyprland. It's placed instead so the pointer keeps the spot
    // it grabbed: grabbed by its top-right corner (the window button), it
    // stays at the top-right corner, a Stage thumbnail growing to its full
    // size included.
    g_grabRel.reset();
    g_grabTarget.reset();
    g_zones = {};
    if (g_dragged.lock()) {
        g_ownPlace      = drawnBox(window);
        g_dragWorkspace = window->m_workspace;
    }
    if (mode == MBIND_MOVE && window && !window->isFloating()) {
        const CBox     before = target->position();
        const Vector2D grab   = g_pInputManager->getMouseCoordsInternal();
        g_grabbedAt           = grab;
        if (before.w >= 1 && before.h >= 1) {
            g_grabRel    = Vector2D{std::clamp((grab.x - before.x) / before.w, 0.0, 1.0), std::clamp((grab.y - before.y) / before.h, 0.0, 1.0)};
            g_grabTarget = target;
        }
    }
    ((beginDragFn)g_hkDragBegin->m_original)(self, target, mode, edge, exclusive);
    keepGrab(target);
    if (window && (mode == MBIND_MOVE || mode >= MBIND_RESIZE) && g_layoutManager->dragController()->target()) {
        g_dragAnnounced = true;
        const auto addr = std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get()));
        announceDrag("better-layouts:drag " + addr);
        if (g_draggedOnStage)
            g_zonesAsked = g_pEventLoopManager->doLaterLock([addr] {
                HyprlandAPI::invokeHyprctlCommand("eval", std::format("local s = _G.omarchy_stage; if s and s.drop_zones then s.drop_zones('{}') end", addr));
            });
    }
}

// _G.omarchy_stage.resize_drag(address, dx, grab_x, done): dx is the sideways
// motion since the last report, grab_x where the pointer took the window.
static void reportResize(const PHLWINDOW& window, bool done) {
    const auto addr = std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get()));
    const auto dx   = g_resizeDx;
    g_resizeDx      = 0;
    HyprlandAPI::invokeHyprctlCommand("eval",
                                         std::format("local s = _G.omarchy_stage; if s and s.resize_drag then s.resize_drag('{}', {}, {}, {}) end", addr, dx,
                                                     (int)g_resizeGrabX, done ? "true" : "false"));
}

typedef void (*resizeFn)(Layout::CLayoutManager*, const Vector2D&, SP<Layout::ITarget>, Layout::eRectCorner);
static void hkResize(Layout::CLayoutManager* self, const Vector2D& delta, SP<Layout::ITarget> target, Layout::eRectCorner corner) {
    const auto resized = g_resized.lock();
    if (resized && target && target->window() == resized) {
        // Deferred like hover; motion piles up until the report runs.
        g_resizeDx += delta.x;
        g_resizeReport = g_pEventLoopManager->doLaterLock([] {
            if (const auto w = g_resized.lock(); w && g_resizeDx != 0)
                reportResize(w, false);
        });
        return; // a Lua layout does nothing with it but lay out again
    }
    ((resizeFn)g_hkResize->m_original)(self, delta, target, corner);
}

typedef bool (*endDragFn)(Layout::CLayoutManager*);
static bool hkEndDrag(Layout::CLayoutManager* self) {
    unmarkTarget();
    if (const auto resized = g_resized.lock()) {
        g_resized.reset();
        g_resizeReport.reset();
        g_dropReport = g_pEventLoopManager->doLaterLock([w = PHLWINDOWREF{resized}] {
            if (const auto window = w.lock())
                reportResize(window, true);
        });
    }
    const auto window = g_dragged.lock();
    const auto pos    = dropPoint(window);
    g_dropPoint       = window ? std::optional<Vector2D>(pos) : std::nullopt;
    // Still reported as dragged while Hyprland puts it back in the layout,
    // so its slot is never given away.
    const auto result = ((endDragFn)g_hkDragEnd->m_original)(self);
    g_dropPoint.reset();
    g_grabRel.reset();
    g_grabTarget.reset();
    if (g_dragAnnounced) {
        g_dragAnnounced = false;
        announceDrag("better-layouts:drop");
    }
    const bool stage  = g_draggedOnStage;
    g_dragged.reset();
    g_draggedOnStage = false;
    // not put back in a tiled layout (dropped into a group, closed...)
    dropPlaceholder();
    if (window && stage) {
        const auto addr = std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get()));
        g_dropReport    = g_pEventLoopManager->doLaterLock([addr, pos] {
            HyprlandAPI::invokeHyprctlCommand("eval",
                                                 std::format("local s = _G.omarchy_stage; if s and s.drop then s.drop('{}', {}, {}) end", addr, (int)pos.x, (int)pos.y));
        });
    }
    return result;
}

// --- keyboard --------------------------------------------------------------

// ALT by hardware key, or by what the keymap makes of the key (remapped keys,
// virtual keyboards with their own keymaps).
static bool isAlt(uint32_t keycode) {
    if (keycode == KEY_LEFTALT || keycode == KEY_RIGHTALT)
        return true;
    const auto keyboard = g_pSeatManager->m_keyboard.lock();
    if (!keyboard || !keyboard->m_xkbStaticState)
        return false;
    const auto sym = xkb_state_key_get_one_sym(keyboard->m_xkbStaticState, keycode + 8);
    return sym == XKB_KEY_Alt_L || sym == XKB_KEY_Alt_R;
}

static void onKey(const IKeyboard::SKeyEvent& e) {
    if (!g_watchAlt || e.state != WL_KEYBOARD_KEY_STATE_RELEASED || !isAlt(e.keycode))
        return;
    g_watchAlt  = false;
    g_altReport = g_pEventLoopManager->doLaterLock(
        [] { HyprlandAPI::invokeHyprctlCommand("eval", "local s = _G.omarchy_stage; if s and s.tab_commit then s.tab_commit() end"); });
}

// --- damage ----------------------------------------------------------------

// Damage arrives in the app's full-size coordinates; just redraw the whole
// (small) thumbnail instead.
typedef void (*damageSurfaceFn)(void*, SP<CWLSurfaceResource>, double, double, double);
static void hkDamageSurface(void* self, SP<CWLSurfaceResource> surface, double x, double y, double scale) {
    const auto window = windowOf(surface);
    if (window && fullSize(window.get())) {
        g_pHyprRenderer->damageWindow(window);
        return;
    }
    ((damageSurfaceFn)g_hkDamage->m_original)(self, surface, x, y, scale);
}

// --- Lua API: hl.plugin.stagethumbs.* -------------------------------------

static uintptr_t addressArg(lua_State* L, int idx) {
    const char* str = luaL_checkstring(L, idx);
    return std::stoull(str, nullptr, 16);
}

// set(address, w, h): show this window as a thumbnail of a w x h window
static int luaSet(lua_State* L) {
    const auto addr = addressArg(L, 1);
    const auto w    = luaL_checknumber(L, 2);
    const auto h    = luaL_checknumber(L, 3);
    if (w >= 1 && h >= 1)
        g_full[addr] = Vector2D{w, h}.floor();
    return 0;
}

// clear(address): back to a normal window
static int luaClear(lua_State* L) {
    const auto addr = addressArg(L, 1);
    g_full.erase(addr);
    if (addr == g_hovered)
        reportHover(0);
    return 0;
}

// watch_alt(): call _G.omarchy_stage.tab_commit() when ALT is next released
static int luaWatchAlt(lua_State* L) {
    g_watchAlt = true;
    return 0;
}

static int luaLoaded(lua_State* L) {
    lua_pushboolean(L, 1);
    return 1;
}

// dragging(): the address of the tiled stage window being dragged, or nil.
static int luaDragging(lua_State* L) {
    const auto window = g_dragged.lock();
    if (!window) {
        lua_pushnil(L);
        return 1;
    }
    lua_pushstring(L, std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get())).c_str());
    return 1;
}

// --- the window buttons' move button ---------------------------------------

// Better Layouts' window buttons are a shell surface, which can't move a
// window itself. Pressing their move button calls move(address), which begins
// the same drag as SUPER + drag, so all of the above applies; the release of
// the left button, seen here before the shell gets it, ends it. The press went
// to the shell, so the button's state is followed here too: a press already
// let go when the call comes gets no drag, which would never end.
static bool                g_leftDown   = false;
static bool                g_buttonDrag = false;
static CHyprSignalListener g_buttonListener;

static void endButtonDrag() {
    if (!g_buttonDrag)
        return;
    g_buttonDrag = false;
    if (g_layoutManager->dragController()->target())
        g_layoutManager->endDragTarget();
}

static void onMouseButton(const IPointer::SButtonEvent& e) {
    if (e.button != BTN_LEFT)
        return;
    g_leftDown = e.state == WL_POINTER_BUTTON_STATE_PRESSED;
    if (!g_leftDown)
        endButtonDrag();
}

// move(address): drag this window as SUPER + drag does, but held by its
// middle, until the left button is let go: a tiled one with all of the above, a floating one (when
// floating windows have the window button) as Hyprland moves it. True when
// the drag began.
static int luaMove(lua_State* L) {
    const auto addr = addressArg(L, 1);
    PHLWINDOW  window;
    for (const auto& w : Desktop::viewState()->windows()) {
        if (reinterpret_cast<uintptr_t>(w.get()) == addr) {
            window = w;
            break;
        }
    }
    bool began = false;
    if (window && Desktop::View::validMapped(window) && !Fullscreen::controller()->isFullscreen(window) && window->layoutTarget() && g_leftDown &&
        !g_buttonDrag && !g_layoutManager->dragController()->target()) {
        // Held by its middle, not by the corner the button is in: the pointer
        // jumps there before the drag begins, and the window stays put. The
        // middle is where it lands (dropPoint), so the pointer shows it.
        const Vector2D from = g_pInputManager->getMouseCoordsInternal();
        Pointer::mgr()->warpTo(drawnBox(window).middle());
        g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_MOVE);
        // Hyprland refuses some (a window that isn't mapped, no workspace)
        began        = !!g_layoutManager->dragController()->target();
        g_buttonDrag = began;
        if (!began)
            Pointer::mgr()->warpTo(from);
        else // marked from the start, before the pointer moves
            g_markLater = g_pEventLoopManager->doLaterLock([] { markTarget(); });
    }
    lua_pushboolean(L, began);
    return 1;
}

// --- the dock's clicks -----------------------------------------------------

// Omarchy's dock goes to an app's open window on a left click and opens a new
// one on a middle click. dock(true, depth) swaps the two on its icons, for
// every app: depth is how far the icons reach from the dock's screen edge, so
// the dock's menus, inward of them, keep their clicks. The dock acts on the
// release, so a press is held back until then: let go in place it is sent as
// the other button, and moved with the left button it is sent as it was,
// late, so dragging icons (and the dock) still works.
static bool                g_dockSwap  = false;
static double              g_dockDepth = 0;
static uint32_t            g_dockHeld  = 0; // the button held back, 0: none
static bool                g_dockMoved = false;
static bool                g_dockPass  = false; // our own events, let through
static Vector2D            g_dockFrom;
static CHyprSignalListener g_moveListener;

static bool overDockIcons() {
    const auto surface = g_pSeatManager->m_state.pointerFocus.lock();
    const auto wl      = surface ? Desktop::View::CWLSurface::fromResource(surface) : nullptr;
    const auto layer   = wl ? Desktop::View::CLayerSurface::fromView(wl->view()) : nullptr;
    if (!layer || layer->m_namespace != "omarchy-dock" || !layer->m_layerSurface)
        return false;
    const auto box    = layer->m_geometry;
    const auto mouse  = g_pInputManager->getMouseCoordsInternal();
    const auto anchor = layer->m_layerSurface->m_current.anchor;
    // anchored to every edge but the one across from its own
    if (!(anchor & ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP))
        return mouse.y >= box.y + box.h - g_dockDepth;
    if (!(anchor & ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM))
        return mouse.y < box.y + g_dockDepth;
    if (!(anchor & ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT))
        return mouse.x >= box.x + box.w - g_dockDepth;
    if (!(anchor & ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT))
        return mouse.x < box.x + g_dockDepth;
    return false;
}

static void sendDockButton(uint32_t timeMs, uint32_t button, wl_pointer_button_state state) {
    g_dockPass = true;
    g_pInputManager->onMouseButton(IPointer::SButtonEvent{.timeMs = timeMs, .button = button, .state = state, .mouse = true}, g_pSeatManager->m_mouse.lock());
    g_pSeatManager->sendPointerFrame();
    g_dockPass = false;
}

// SUPER + drag and the like keep their clicks (Caps and Num Lock don't count).
static bool modifierHeld() {
    using enum Input::eKeyboardModifiers;
    const auto held = static_cast<uint8_t>(g_pInputManager->getModsFromAllKBs());
    return held & (uint8_t(HL_MODIFIER_SHIFT) | uint8_t(HL_MODIFIER_CTRL) | uint8_t(HL_MODIFIER_ALT) | uint8_t(HL_MODIFIER_META));
}

// True when the event is held back.
static bool onDockButton(const IPointer::SButtonEvent& e) {
    if (g_dockPass)
        return false;
    if (e.state == WL_POINTER_BUTTON_STATE_PRESSED) {
        if (g_dockHeld || !g_dockSwap || (e.button != BTN_LEFT && e.button != BTN_MIDDLE) || modifierHeld() || !overDockIcons())
            return false;
        g_dockHeld  = e.button;
        g_dockMoved = false;
        g_dockFrom  = g_pInputManager->getMouseCoordsInternal();
        return true;
    }
    if (!g_dockHeld || e.button != g_dockHeld)
        return false;
    const auto held = g_dockHeld;
    g_dockHeld      = 0;
    if (!g_dockMoved && overDockIcons()) {
        const uint32_t other = held == BTN_LEFT ? BTN_MIDDLE : BTN_LEFT;
        sendDockButton(e.timeMs, other, WL_POINTER_BUTTON_STATE_PRESSED);
        sendDockButton(e.timeMs, other, WL_POINTER_BUTTON_STATE_RELEASED);
    }
    return true;
}

static void onDockMove() {
    if (!g_dockHeld || g_dockMoved || g_pInputManager->getMouseCoordsInternal().distance(g_dockFrom) < 4)
        return;
    g_dockMoved = true;
    if (g_dockHeld != BTN_LEFT)
        return; // the middle button drags nothing: no click either
    g_dockHeld = 0; // a drag: the real release goes through as it is
    timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    sendDockButton(now.tv_sec * 1000 + now.tv_nsec / 1000000, BTN_LEFT, WL_POINTER_BUTTON_STATE_PRESSED);
}

// dock(on, depth)
static PHLWINDOW windowAt(uintptr_t addr) {
    for (const auto& w : Desktop::viewState()->windows()) {
        if (w && reinterpret_cast<uintptr_t>(w.get()) == addr)
            return w;
    }
    return nullptr;
}

// master_empty(workspace id): where the empty main spot of a Master workspace
// is (x, y, width, height), or nil.
static int luaMasterEmpty(lua_State* L) {
    const auto id = static_cast<int64_t>(luaL_checknumber(L, 1));
    for (const auto& w : Desktop::viewState()->windows()) {
        if (!w || !w->m_workspace || w->m_workspace->numberedID().value_or(0) != id)
            continue;
        const auto algo = masterOf(w->m_workspace);
        const auto it   = g_emptyMain.find(algo);
        if (!algo || !mainIsEmpty(algo) || it == g_emptyMain.end())
            return 0;
        for (const double v : {it->second.x, it->second.y, it->second.w, it->second.h})
            lua_pushnumber(L, v);
        return 4;
    }
    return 0;
}

// master_main(address, true): a window of the stack takes the empty main
// spot; false: the main window joins the stack and leaves the spot empty.
// Returns whether it did.
static int luaMasterMain(lua_State* L) {
    const auto window = windowAt(addressArg(L, 1));
    const bool main   = lua_toboolean(L, 2);
    const auto algo   = window && !window->isFloating() ? masterOf(window->m_workspace) : nullptr;
    const auto node   = algo ? algo->getNodeFromTarget(window->layoutTarget()) : nullptr;
    bool       done   = false;
    if (g_keepMainEmpty && node && node->isMaster != main) {
        const auto masters = std::ranges::count_if(masterNodes(algo), [](const auto& n) { return n->isMaster; });
        if (masters == (main ? 0 : 1)) {
            const float share = node->percMaster;
            node->isMaster    = main;
            setMainShare(algo, share);
            algo->recalculate();
            done = true;
        }
    }
    lua_pushboolean(L, done);
    return 1;
}

// master_share(workspace id, share): the main window's width kept from before,
// for the windows to come and those there.
static int luaMasterShare(lua_State* L) {
    const auto id    = static_cast<int64_t>(luaL_checknumber(L, 1));
    const auto share = static_cast<float>(luaL_checknumber(L, 2));
    if (!g_keepMainEmpty || id <= 0 || share < 0.05F || share > 0.95F)
        return 0;
    g_mainShare[id] = share;
    for (const auto& w : Desktop::viewState()->windows()) {
        const auto algo = w && workspaceNumber(w->m_workspace) == id ? masterOf(w->m_workspace) : nullptr;
        if (!algo)
            continue;
        if (!masterNodes(algo).empty() && std::abs(mainShare(algo) - share) > 0.0005F) {
            setMainShare(algo, share);
            algo->recalculate();
        }
        break;
    }
    return 0;
}

static CMasterAlgorithm* masterOn(int64_t id) {
    for (const auto& w : Desktop::viewState()->windows()) {
        if (w && !w->isFloating() && workspaceNumber(w->m_workspace) == id) {
            if (const auto algo = masterOf(w->m_workspace))
                return algo;
        }
    }
    return nullptr;
}

// The stack in its order, and whether its windows are side by side (the main
// window above or below) and not one above the other. Empty with the main
// window in the centre, which has a stack on each side.
static std::vector<SP<SMasterNodeData>> stackOf(CMasterAlgorithm* self, bool& sideways) {
    std::vector<SP<SMasterNodeData>> stack;
    for (const auto& n : masterNodes(self)) {
        if (!n->isMaster)
            stack.push_back(n);
    }
    const auto same = [&](auto get) { return std::ranges::all_of(stack, [&](const auto& n) { return std::abs(get(n) - get(stack.front())) < 1; }); };
    sideways        = stack.size() > 1 && !same([](const auto& n) { return n->position.x; });
    if (sideways && !same([](const auto& n) { return n->position.y; }))
        stack.clear();
    return stack;
}

// master_stack(workspace id): each window of a Master workspace's stack, in
// order, as its address and its share of the stack's height.
static int luaMasterStack(lua_State* L) {
    const auto algo = masterOn(static_cast<int64_t>(luaL_checknumber(L, 1)));
    if (!algo)
        return 0;
    bool       sideways = false;
    const auto stack    = stackOf(algo, sideways);
    double     total    = 0;
    for (const auto& n : stack)
        total += sideways ? n->size.x : n->size.y;
    if (total <= 0 || !lua_checkstack(L, static_cast<int>(stack.size()) * 2))
        return 0;
    int count = 0;
    for (const auto& n : stack) {
        lua_pushstring(L, std::format("0x{:x}", windowAddress(n->pTarget.lock())).c_str());
        lua_pushnumber(L, (sideways ? n->size.x : n->size.y) / total);
        count += 2;
    }
    return count;
}

// master_heights(workspace id, share, ...): the stack's shares of the height,
// one a window, in its order. Returns whether they were set.
static int luaMasterHeights(lua_State* L) {
    static const auto   SMART    = CConfigValue<Config::INTEGER>("master:smart_resizing");
    const auto          algo     = masterOn(static_cast<int64_t>(luaL_checknumber(L, 1)));
    bool                sideways = false;
    const auto          stack    = algo ? stackOf(algo, sideways) : std::vector<SP<SMasterNodeData>>{};
    std::vector<double> shares;
    double              total = 0;
    for (int i = 2; i <= lua_gettop(L); ++i) {
        shares.push_back(std::max(0.02, static_cast<double>(luaL_checknumber(L, i))));
        total += shares.back();
    }
    const bool fits = stack.size() > 1 && shares.size() == stack.size();
    if (fits) {
        // Hyprland counts in windows: 1 is an even share, of the whole height,
        // or without smart_resizing of what the windows above leave.
        double left = 1;
        for (size_t i = 0; i < stack.size(); ++i) {
            const double share  = shares[i] / total;
            stack[i]->percSize  = static_cast<float>(*SMART ? share * stack.size() : share * (stack.size() - i) / std::max(left, 0.01));
            left               -= share;
        }
        algo->recalculate();
    }
    lua_pushboolean(L, fits);
    return 1;
}

// master_left(address): whether the window was the main one when it last left
// a Master layout; nil when another one left since, or it is back.
static int luaMasterLeft(lua_State* L) {
    const auto addr = addressArg(L, 1);
    if (!g_keepMainEmpty || !addr || addr != g_masterLeft)
        return 0;
    lua_pushboolean(L, g_masterLeftWasMain);
    return 1;
}

// master_filled(address): whether the window, the last to come to a Master
// layout, found no main window there and took the spot.
static int luaMasterFilled(lua_State* L) {
    const auto addr = addressArg(L, 1);
    lua_pushboolean(L, g_keepMainEmpty && addr && addr == g_masterFilled);
    return 1;
}

// zones(address, column x, width, middle x, y, w, h, then x, y, w, h for each
// thumbnail): Stage's drop places for this drag (stage.lua, drop_zones).
static int luaZones(lua_State* L) {
    const auto n = [L](int i) { return static_cast<double>(luaL_checknumber(L, i)); };
    g_zones = {.window = addressArg(L, 1), .columnX = n(2), .columnW = n(3), .middle = CBox{n(4), n(5), n(6), n(7)}, .thumbs = {}};
    for (int i = 8; i + 3 <= lua_gettop(L); i += 4)
        g_zones.thumbs.emplace_back(n(i), n(i + 1), n(i + 2), n(i + 3));
    if (g_dragged.lock())
        g_markLater = g_pEventLoopManager->doLaterLock([] { markTarget(); });
    return 0;
}

// marked(): the place marked now (x, y, width, height), or nothing.
static int luaMarked(lua_State* L) {
    if (!g_marked)
        return 0;
    for (const double v : {g_marked->x, g_marked->y, g_marked->w, g_marked->h})
        lua_pushnumber(L, v);
    return 4;
}

// from_below(workspace name): a special workspace that has just started to
// slide in from the top of the screen, or out over it (Omarchy's animation for
// all of them), does so at the bottom instead. Called as it starts, before a
// frame shows it; one that isn't sliding that way stays as it is.
static int luaFromBelow(lua_State* L) {
    const std::string name = luaL_checkstring(L, 1);
    for (const auto& ws : State::workspaceState()->workspacesCopy()) {
        if (!ws || ws->addressableName() != name || !ws->m_renderOffset)
            continue;
        const auto from = ws->m_renderOffset->value(), to = ws->m_renderOffset->goal();
        if (to.y < 0)
            *ws->m_renderOffset = Vector2D{to.x, -to.y};
        if (from.y < 0)
            ws->m_renderOffset->setValue(Vector2D{from.x, -from.y});
    }
    return 0;
}

static int luaDock(lua_State* L) {
    g_dockDepth = luaL_optnumber(L, 2, 0);
    g_dockSwap  = lua_toboolean(L, 1) && g_dockDepth > 0;
    return 0;
}

// --- plugin lifecycle ------------------------------------------------------

static void* find(const std::string& name, const std::string& demangled) {
    for (const auto& match : HyprlandAPI::findFunctionsByName(PHANDLE, name)) {
        if (match.demangled.find(demangled) != std::string::npos)
            return match.address;
    }
    throw std::runtime_error("stagethumbs: could not find " + demangled);
}

static CFunctionHook* hook(const std::string& name, const std::string& demangled, void* fn) {
    auto* h = HyprlandAPI::createFunctionHook(PHANDLE, find(name, demangled), fn);
    if (!h || !h->hook())
        throw std::runtime_error("stagethumbs: could not hook " + demangled);
    return h;
}

// Like hook(), for a feature the plugin can do without: nullptr if it can't.
static CFunctionHook* tryHook(const std::string& name, const std::string& demangled, void* fn) {
    try {
        return hook(name, demangled, fn);
    } catch (const std::exception& e) {
        std::fprintf(stderr, "%s\n", e.what());
        return nullptr;
    }
}

struct SHookSpec {
    CFunctionHook** slot;
    const char*     name;
    const char*     demangled;
    void*           fn;
};

// All the hooks of one feature, or none of them.
static void hookAll(std::initializer_list<SHookSpec> specs) {
    for (const auto& spec : specs) {
        *spec.slot = tryHook(spec.name, spec.demangled, spec.fn);
        if (*spec.slot)
            continue;
        for (const auto& other : specs) {
            if (*other.slot)
                HyprlandAPI::removeFunctionHook(PHANDLE, *other.slot);
            *other.slot = nullptr;
        }
        return;
    }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    if (__hyprland_api_get_hash() != std::string{__hyprland_api_get_client_hash()})
        throw std::runtime_error("stagethumbs: built for a different Hyprland version, rebuild it (make -C ~/.config/omarchy/plugins/hamilton-jr.better-layouts/hypr/stagethumbs)");

    g_hkSendSize   = hook("sendWindowSize", "CWindowTarget::sendWindowSize", (void*)&hkSendWindowSize);
    g_hkUV         = hook("calculateUVForSurface", "IElementRenderer::calculateUVForSurface", (void*)&hkCalculateUVForSurface);
    g_hkTexBox     = hook("getTexBox", "CSurfacePassElement::getTexBox", (void*)&hkGetTexBox);
    g_hkFocus      = hook("setPointerFocus", "CSeatManager::setPointerFocus", (void*)&hkSetPointerFocus);
    g_hkMotion     = hook("sendPointerMotion", "CSeatManager::sendPointerMotion", (void*)&hkSendPointerMotion);
    g_hkDamage     = hook("damageSurface", "::damageSurface(", (void*)&hkDamageSurface);
    g_hkDragBegin  = hook("beginDragTarget", "CLayoutManager::beginDragTarget", (void*)&hkBeginDrag);
    g_hkDragEnd    = hook("endDragTarget", "CLayoutManager::endDragTarget", (void*)&hkEndDrag);
    g_hkUpdateDrag = hook("updateDragWindow", "CDragStateController::updateDragWindow", (void*)&hkUpdateDrag);
    g_hkResize     = hook("resizeTarget", "CLayoutManager::resizeTarget", (void*)&hkResize);
    g_hkDwRemove   = hook("removeTarget", "CDwindleAlgorithm::removeTarget", (void*)&hkDwRemove);
    g_hkDwAdd      = hook("addTarget", "CDwindleAlgorithm::addTarget", (void*)&hkDwAdd);
    g_hkDwRecalc   = hook("recalcSizePosRecursive", "SDwindleNodeData::recalcSizePosRecursive", (void*)&hkDwRecalc);

    // The placeholders in Layout Master and Scroll reach further into
    // Hyprland: if a version can't take these hooks, those layouts just drag
    // the Hyprland way. The thumbnails and the rest still load.
    g_hkSetPos = tryHook("setPositionGlobal", "CWindowTarget::setPositionGlobal", (void*)&hkSetPositionGlobal);
    if (g_hkSetPos) {
        hookAll({{&g_hkMaRemove, "removeTarget", "CMasterAlgorithm::removeTarget", (void*)&hkMaRemove},
                 {&g_hkMaMoved, "movedTarget", "CMasterAlgorithm::movedTarget", (void*)&hkMaMoved},
                 {&g_hkMaCalc, "calculateWorkspace", "CMasterAlgorithm::calculateWorkspace", (void*)&hkMaCalculate}});
        if (g_hkMaCalc) {
            hookAll({{&g_hkMaAdd, "addTarget", "CMasterAlgorithm::addTarget", (void*)&hkMaAdd},
                     {&g_hkMaResize, "resizeTarget", "CMasterAlgorithm::resizeTarget", (void*)&hkMaResize},
                     {&g_hkMaNext, "getNextCandidate", "CMasterAlgorithm::getNextCandidate", (void*)&hkMaNext},
                     {&g_hkMaSize, "predictSizeForNewTarget", "CMasterAlgorithm::predictSizeForNewTarget", (void*)&hkMaSize}});
            g_noWindow      = makeShared<CNoWindowTarget>();
            g_keepMainEmpty = !!g_hkMaAdd;
        }
        hookAll({{&g_hkScRemove, "removeTarget", "CScrollingAlgorithm::removeTarget", (void*)&hkScRemove},
                 {&g_hkScMoved, "movedTarget", "CScrollingAlgorithm::movedTarget", (void*)&hkScMoved},
                 {&g_hkScRecalc, "recalculate", "SScrollingData::recalculate", (void*)&hkScRecalculate}});
    }

    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "set", luaSet);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "clear", luaClear);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "loaded", luaLoaded);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "watch_alt", luaWatchAlt);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "dragging", luaDragging);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "move", luaMove);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "dock", luaDock);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_empty", luaMasterEmpty);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_main", luaMasterMain);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_share", luaMasterShare);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_stack", luaMasterStack);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_heights", luaMasterHeights);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_left", luaMasterLeft);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "master_filled", luaMasterFilled);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "from_below", luaFromBelow);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "zones", luaZones);
    HyprlandAPI::addLuaFunction(PHANDLE, "stagethumbs", "marked", luaMarked);

    g_keyListener = Event::bus()->m_events.input.keyboard.key.listen([](IKeyboard::SKeyEvent e, Event::SCallbackInfo&) { onKey(e); });
    // a window closed while dragged: don't leave its placeholder behind
    g_closeListener = Event::bus()->m_events.window.close.listen([](PHLWINDOW w) {
        if (g_placeholder.target && w && g_placeholder.target->window() == w)
            g_placeholderCleanup = g_pEventLoopManager->doLaterLock([] { dropPlaceholder(); });
    });
    // Every drag ends here, also one Hyprland refuses as it starts.
    g_dragEndedListener = g_layoutManager->dragController()->m_events.ended.listen([] {
        unmarkTarget();
        clearDragTag();
        reportShare();
    });
    // The window has moved with the pointer by the time this runs, and a fast
    // mouse's many motions make one.
    g_dragMovedListener = g_layoutManager->dragController()->m_events.motion.listen([] {
        if (g_dragged.lock())
            g_markLater = g_pEventLoopManager->doLaterLock([] { markTarget(); });
    });
    g_renderListener = Event::bus()->m_events.render.stage.listen([](Event::SRenderStageEvent e) {
        if (e.stage == RENDER_POST_WINDOWS && g_marked && e.context)
            drawMark(e.context->get(), e.monitor);
    });
    g_buttonListener    = Event::bus()->m_events.input.mouse.button.listen([](IPointer::SButtonEvent e, Event::SCallbackInfo& info) {
        if (onDockButton(e)) {
            info.cancelled = true;
            return;
        }
        onMouseButton(e);
    });
    g_moveListener = Event::bus()->m_events.input.mouse.move.listen([](Vector2D, Event::SCallbackInfo&) { onDockMove(); });

    return {"stagethumbs", "True miniatures for the Lua stage layout", "sulejman", "0.7"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_renderListener.reset();
    g_dragMovedListener.reset();
    g_zonesAsked.reset();
    unmarkTarget();
    g_buttonListener.reset();
    g_moveListener.reset();
    endButtonDrag(); // while the hooks are still in
    dropPlaceholder();
    g_masterFocus.reset();
    g_shareReport.reset();
    fillEmptyMains();
    g_keyListener.reset();
    g_closeListener.reset();
    g_dragEndedListener.reset();
    clearDragTag();
    g_placeholderCleanup.reset();
    g_resizeReport.reset();
    g_resized.reset();
    g_hoverReport.reset(); // drop pending reports before our code is unloaded
    g_altReport.reset();
    g_dropReport.reset();
    g_dragged.reset();
    g_full.clear();
    for (auto* h : {g_hkSendSize, g_hkUV, g_hkTexBox, g_hkFocus, g_hkMotion, g_hkDamage, g_hkDragBegin, g_hkDragEnd, g_hkUpdateDrag, g_hkResize, g_hkDwRemove, g_hkDwAdd, g_hkDwRecalc, g_hkMaRemove,
                     g_hkMaMoved, g_hkMaCalc, g_hkMaAdd, g_hkMaResize, g_hkMaNext, g_hkMaSize, g_hkScRemove, g_hkScMoved, g_hkScRecalc, g_hkSetPos}) {
        if (h)
            HyprlandAPI::removeFunctionHook(PHANDLE, h);
    }
    for (const char* fn : {"set", "clear", "loaded", "watch_alt", "dragging", "move", "dock", "master_empty", "master_main", "master_share", "master_stack", "master_heights", "master_left", "master_filled", "from_below", "zones", "marked"})
        HyprlandAPI::removeLuaFunction(PHANDLE, "stagethumbs", fn);
}
