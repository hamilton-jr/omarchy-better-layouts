import QtQuick
import QtQuick.Shapes

// The omarchy wordmark (the path of Omarchy's own logo.svg) at any size, for
// the button in the middle of the dock (CenterSlot.qmlpart): in one colour, or
// in the splash screen's shaded bands, each a slice of its 19-row pixel grid.
Item {
  id: wordmark

  property color color: "white"
  property bool shaded: false

  readonly property real sourceWidth: 1215
  readonly property real sourceHeight: 285
  readonly property string path: "M720 120h-15v15h-14.998v14.999l-60.002.001v15.002l90-.002v.002h.002l-.002 89.998h-15v15h-13v15h-17v-89.998h-45v90l-45-.002v-89.998h-14.998v-30h14.998v-15.002h-14.998v-30.001h14.998v-75h15v-14.997h15v-15.002h105.002zm-90-.001h45v-74.997h-45z M105 30.002h15v14.997h15v180.001h-15v15h-15v15.002h-75v-15.002h-15v-15h-15v-180.001h15v-14.997h15v-15.002h75zm-60 194.998h45v-179.998h-45z M300 15h60v15h15v14.999h15v180.001h-15v15h-15v15h-15l-.004-209.998h-44.994v-.002h-.002v210.002h-45v-210h-44.998v179.997h-.002v30.003h-15v-15.002h-15v-15h-14.998v-180.001h14.998v-14.999h15v-15h60v-15h45z M555 225h-15v15h-15v15h-15v-105.001l-44.998.001v105.002h-45.002v-105.002h-15v-30.001h15v-75h15.002v-14.997h15v-15.002h105zm-89.998-105.001h44.998v-74.997h-44.998z M885 75h-15v15h-15v15h-15v-59.998h-45v179.998h45v-59.998h15v14.997h15v15.001h15v30h-15v15h-15v15.002l-105-.002v-210.001h14.998v-14.997h15.002v-15.002h105z M960 119.999h45v-104.999h15v15h15v14.999h15v75.001h15v15h-15v90h-15v15h-15v15h-15v-105h-45v105.002l-45-.002v-105h-30v-15h15v-15.001h15v-75h15v-14.997h15v-15.002h15z M1125 119.999h45v-104.999h15v15h15v15h15v180h-15v15h-15v15.002l-75-.002v-15h-15v-15h-15v-45.001h15v-14.997-.002h30v60h45v-75h-90v-105.001h15v-14.997h15v-15.002h15z"

  readonly property var bands: {
    var c = color
    if (!shaded) return [{ start: 0, end: 19, color: c }]
    var h = c.hslHue < 0 ? 0 : c.hslHue
    var s = c.hslSaturation
    var mid = Math.max(0.45, Math.min(0.72, c.hslLightness))
    return [
      { start: 0, end: 5, color: Qt.hsla(h, s, Math.min(0.92, mid + (1 - mid) * 0.62), c.a) },
      { start: 5, end: 7, color: Qt.hsla(h, s, Math.min(0.84, mid + (1 - mid) * 0.30), c.a) },
      { start: 7, end: 11, color: Qt.hsla(h, s, mid, c.a) },
      { start: 11, end: 14, color: Qt.hsla(h, s * 0.65, Math.max(0.28, mid * 0.66), c.a) },
      { start: 14, end: 19, color: Qt.hsla(h, s * 0.50, Math.max(0.18, mid * 0.38), c.a) }
    ]
  }

  Repeater {
    model: wordmark.bands

    Item {
      required property var modelData

      y: Math.round(wordmark.height * modelData.start / 19)
      width: wordmark.width
      height: Math.round(wordmark.height * modelData.end / 19) - y
      clip: wordmark.bands.length > 1

      Shape {
        y: -parent.y
        width: wordmark.width
        height: wordmark.height
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
          fillColor: modelData.color
          strokeColor: "transparent"
          strokeWidth: 0
          fillRule: ShapePath.OddEvenFill
          scale: Qt.size(wordmark.width / wordmark.sourceWidth, wordmark.height / wordmark.sourceHeight)

          PathSvg { path: wordmark.path }
        }
      }
    }
  }
}
