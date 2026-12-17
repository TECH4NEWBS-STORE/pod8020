import QtQuick 2.0
import Sailfish.Silica 1.0

// A keypad-focusable row button. Enter/OK activates; Left/Right step a value.
BackgroundItem {
    id: btn
    property alias text: lbl.text
    property alias value: valueLbl.text
    property string description: ""
    signal activated()
    signal stepLeft()
    signal stepRight()

    width: parent ? parent.width : 0
    height: Theme.itemSizeSmall + (descLbl.visible ? descLbl.height : 0)
    highlighted: down || activeFocus

    onClicked: { forceActiveFocus(); activated() }

    Rectangle {
        width: Theme.paddingSmall; height: parent.height
        color: Theme.highlightColor
        visible: btn.activeFocus
    }
    Label {
        id: lbl
        anchors {
            left: parent.left; leftMargin: Theme.horizontalPageMargin
            right: valueLbl.left; rightMargin: Theme.paddingMedium
            top: parent.top; topMargin: (Theme.itemSizeSmall - height) / 2
        }
        truncationMode: TruncationMode.Fade
        font.bold: btn.activeFocus
        color: btn.highlighted ? Theme.highlightColor : Theme.primaryColor
    }
    Label {
        id: valueLbl
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: lbl.verticalCenter }
        color: btn.highlighted ? Theme.highlightColor : Theme.secondaryColor
        font.pixelSize: Theme.fontSizeSmall
    }
    Label {
        id: descLbl
        visible: btn.description.length > 0
        text: btn.description
        anchors { left: lbl.left; right: parent.right; rightMargin: Theme.horizontalPageMargin; top: lbl.bottom }
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: btn.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
    }

    Keys.onPressed: {
        var k = event.key
        if (event.isAutoRepeat) return
        if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Select || k === Qt.Key_Space) {
            activated(); event.accepted = true
        } else if (k === Qt.Key_Left) { stepLeft(); event.accepted = true }
        else if (k === Qt.Key_Right) { stepRight(); event.accepted = true }
    }
}
