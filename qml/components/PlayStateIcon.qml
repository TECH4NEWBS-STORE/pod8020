import QtQuick 2.0
import Sailfish.Silica 1.0

// Drawn play / pause marker (no reliance on font glyphs).
Item {
    id: icon
    property bool playing: false
    property color color: Theme.highlightColor
    width: Theme.iconSizeSmall * 0.75
    height: width

    Row {
        visible: !icon.playing
        anchors.centerIn: parent
        spacing: icon.width * 0.22
        Rectangle { width: icon.width * 0.28; height: icon.height * 0.9; color: icon.color }
        Rectangle { width: icon.width * 0.28; height: icon.height * 0.9; color: icon.color }
    }
    Canvas {
        id: tri
        visible: icon.playing
        anchors.fill: parent
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.fillStyle = icon.color
            ctx.beginPath()
            ctx.moveTo(width * 0.15, height * 0.05)
            ctx.lineTo(width * 0.95, height * 0.5)
            ctx.lineTo(width * 0.15, height * 0.95)
            ctx.closePath()
            ctx.fill()
        }
    }
    onColorChanged: tri.requestPaint()
}
