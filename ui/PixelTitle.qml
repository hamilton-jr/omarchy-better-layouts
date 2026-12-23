import QtQuick
import QtQuick.Shapes
import "PixelFont.js" as PixelFont

// A line of text in the Omarchy wordmark's letters (PixelFont.js), in the
// theme's accent colour cut into the splash screen's shaded bands, as the
// jun.menu-wordmark bar button draws the logo. `cell` is the size of one
// grid cell in px; the item is as wide as the text.
Item {
  id: title

  property string text: ""
  property real cell: 4
  property color color: "white"

  readonly property var layout: PixelFont.layout(title.text)

  implicitWidth: layout.width * cell
  implicitHeight: PixelFont.rows * cell

  // Lighter at the top, darker at the bottom, by rows of the 19-row grid.
  readonly property var bands: {
    var c = title.color
    var h = c.hslHue < 0 ? 0 : c.hslHue
    var l = c.hslLightness
    var s = c.hslSaturation
    var mid = Math.max(0.45, Math.min(0.72, l))
    return [
      { start: 0, end: 5, color: Qt.hsla(h, s, Math.min(0.92, mid + (1 - mid) * 0.62), c.a) },
      { start: 5, end: 7, color: Qt.hsla(h, s, Math.min(0.84, mid + (1 - mid) * 0.30), c.a) },
      { start: 7, end: 11, color: Qt.hsla(h, s, mid, c.a) },
      { start: 11, end: 14, color: Qt.hsla(h, s * 0.65, Math.max(0.28, mid * 0.66), c.a) },
      { start: 14, end: 19, color: Qt.hsla(h, s * 0.50, Math.max(0.18, mid * 0.38), c.a) }
    ]
  }

  Repeater {
    model: title.bands

    Item {
      required property var modelData

      y: modelData.start * title.cell
      width: title.width
      height: (modelData.end - modelData.start) * title.cell
      clip: true

      Shape {
        y: -parent.y
        width: title.width
        height: title.height
        // Square cells: no smoothing, which would show a seam between
        // neighbouring rectangles.
        preferredRendererType: Shape.GeometryRenderer
        antialiasing: false

        ShapePath {
          fillColor: modelData.color
          strokeColor: "transparent"
          strokeWidth: 0
          scale: Qt.size(title.cell, title.cell)

          PathSvg { path: title.layout.path }
        }
      }
    }
  }
}
