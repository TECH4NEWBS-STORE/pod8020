import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Keypad-friendly yes/no. Focus starts on "Cancel" so a stray OK is harmless.
ListPage {
    id: page
    property string question
    property string detail
    property var yesAction
    property string yesText: qsTr("Delete")
    title: question
    description: detail
    showThumbs: false
    t9Enabled: false

    Component.onCompleted: {
        addRow({ kind: "action", itemId: "no", title: qsTr("Cancel") })
        addRow({ kind: "action", itemId: "yes", title: yesText })
        list.currentIndex = 0
    }
    onActivated: {
        var act = item.itemId === "yes" ? yesAction : null
        pageStack.pop()
        if (act) act()
    }
}
