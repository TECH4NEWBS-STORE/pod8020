import QtQuick 2.0
import Sailfish.Silica 1.0

// Touch-only player button. Deliberately never takes keyboard focus, so the
// D-pad OK key always goes to play/pause instead of "clicking" a focused button.
Item {
    id: b
    property string iconSource
    property bool active: true
    property bool large: false
    signal clicked()

    width: large ? Theme.itemSizeMedium : Theme.itemSizeSmall
    height: width

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Theme.rgba(Theme.highlightBackgroundColor, mouse.pressed ? 0.5 : (b.large ? 0.2 : 0))
    }
    Image {
        anchors.centerIn: parent
        source: b.iconSource + "?" + (b.active ? Theme.highlightColor : Theme.primaryColor)
        opacity: b.active ? 1 : 0.45
    }
    MouseArea { id: mouse; anchors.fill: parent; onClicked: b.clicked() }
}
