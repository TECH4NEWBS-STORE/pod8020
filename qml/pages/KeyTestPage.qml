import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Diagnostics: shows the Qt key code for every key pressed.
Page {
    id: page
    allowedOrientations: Orientation.Portrait
    focus: true
    onStatusChanged: if (status === PageStatus.Active) page.forceActiveFocus()

    property var names: ({})
    Component.onCompleted: {
        var n = {}
        n[Qt.Key_Up] = "Up"; n[Qt.Key_Down] = "Down"; n[Qt.Key_Left] = "Left"; n[Qt.Key_Right] = "Right"
        n[Qt.Key_Return] = "Return"; n[Qt.Key_Enter] = "Enter"; n[Qt.Key_Select] = "Select"; n[Qt.Key_Space] = "Space"
        n[Qt.Key_Escape] = "Escape"; n[Qt.Key_Back] = "Back"; n[Qt.Key_Backspace] = "Backspace"
        n[Qt.Key_Asterisk] = "*"; n[Qt.Key_NumberSign] = "#"; n[Qt.Key_Menu] = "Menu"
        n[Qt.Key_Call] = "Call"; n[Qt.Key_Hangup] = "Hangup"; n[Qt.Key_Context1] = "Context1"; n[Qt.Key_Context2] = "Context2"
        n[Qt.Key_F1] = "F1"; n[Qt.Key_F2] = "F2"; n[Qt.Key_F3] = "F3"; n[Qt.Key_Home] = "Home"
        n[Qt.Key_VolumeUp] = "VolumeUp"; n[Qt.Key_VolumeDown] = "VolumeDown"; n[Qt.Key_Camera] = "Camera"
        for (var d = 0; d <= 9; d++) n[Qt.Key_0 + d] = String(d)
        names = n
    }

    property int presses: 0

    Keys.onPressed: {
        if (event.isAutoRepeat) { event.accepted = true; return }
        var nm = names[event.key] || (event.text && event.text.trim().length ? "'" + event.text + "'" : "?")
        log.insert(0, { line: nm + "   code " + event.key + " (0x" + event.key.toString(16) + ")" +
                              (event.modifiers ? "  mods 0x" + event.modifiers.toString(16) : "") })
        if (log.count > 40) log.remove(40)
        event.accepted = true
    }

    ListModel { id: log }

    CompactHeader { id: hdr; title: qsTr("Key tester"); description: qsTr("Press keys · Back or tap screen to exit") }

    ListView {
        anchors { top: hdr.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin }
        model: log
        clip: true
        delegate: Label {
            text: model.line
            font.pixelSize: index === 0 ? Theme.fontSizeLarge : Theme.fontSizeSmall
            color: index === 0 ? Theme.highlightColor : Theme.secondaryColor
        }
    }
    MouseArea { anchors.fill: parent; onClicked: pageStack.pop() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: if (page.status === PageStatus.Active && !pageStack.busy && pageStack.currentPage === page) pageStack.pop()
    }
    Keys.onReleased: {
        if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Back) && !event.isAutoRepeat) { event.accepted = true; backTimer.start() }
    }
}
