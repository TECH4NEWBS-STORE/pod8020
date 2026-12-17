import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Long text (show notes, podcast info). Up/Down scroll, * / # page, Left goes back.
Page {
    id: page
    property string title
    property string text
    allowedOrientations: Orientation.Portrait
    focus: true
    onStatusChanged: if (status === PageStatus.Active) page.forceActiveFocus()

    function scrollBy(dy) {
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + dy))
    }
    Keys.onPressed: {
        var k = event.key
        event.accepted = true
        if (k === Qt.Key_Down || k === Qt.Key_8) scrollBy(flick.height * 0.4)
        else if (k === Qt.Key_Up || k === Qt.Key_2) scrollBy(-flick.height * 0.4)
        else if (k === Qt.Key_NumberSign || k === Qt.Key_PageDown) scrollBy(flick.height * 0.9)
        else if (k === Qt.Key_Asterisk || k === Qt.Key_PageUp) scrollBy(-flick.height * 0.9)
        else if (k === Qt.Key_1) flick.contentY = 0
        else if (k === Qt.Key_Left || k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace
                 || k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Select) { if (!event.isAutoRepeat) backTimer.start() }
        else event.accepted = false
    }
    Timer {
        id: backTimer; interval: 150
        onTriggered: if (page.status === PageStatus.Active && pageStack.currentPage === page) pageStack.pop()
    }

    CompactHeader { id: hdr; title: page.title; description: qsTr("Up/Down scroll · OK or Left back") }

    SilicaFlickable {
        id: flick
        anchors { top: hdr.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        contentHeight: body.height + Theme.paddingLarge * 2
        clip: true
        VerticalScrollDecorator {}
        Label {
            id: body
            x: Theme.horizontalPageMargin
            y: Theme.paddingMedium
            width: parent.width - 2 * x
            text: page.text
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.primaryColor
        }
    }
}
