import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    allowedOrientations: Orientation.Portrait

    readonly property var countries: ["us", "gb", "ca", "au", "ie", "nz", "de", "fr", "nl", "se", "no", "fi", "dk", "es", "it", "pl", "br", "mx", "in", "jp"]
    readonly property var backSteps: [5, 10, 15, 20, 30]
    readonly property var fwdSteps: [10, 15, 30, 45, 60, 90]

    onStatusChanged: if (status === PageStatus.Active && !_focused) { _focused = true; first.forceActiveFocus() }
    property bool _focused: false

    function ensureVisible(item) {
        var p = item.mapToItem(flick.contentItem, 0, 0)
        if (p.y < flick.contentY) flick.contentY = Math.max(0, p.y - Theme.paddingLarge)
        else if (p.y + item.height > flick.contentY + flick.height)
            flick.contentY = Math.min(flick.contentHeight - flick.height, p.y + item.height - flick.height + Theme.paddingLarge)
    }
    function step(list, cur, d) {
        var i = list.indexOf(cur)
        if (i < 0) i = 0
        return list[(i + d + list.length) % list.length]
    }
    function stepLocation(d) {
        var locs = Store.locations, i = 0
        if (locs.length === 0) return
        for (var j = 0; j < locs.length; j++) if (locs[j].id === Store.settings.location) i = j
        Store.setSetting("location", locs[(i + d + locs.length) % locs.length].id)
    }

    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer { id: backTimer; interval: 200
            onTriggered: if (page.status === PageStatus.Active && pageStack.currentPage === page) pageStack.pop() }
    Keys.onPressed: {
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Back || event.key === Qt.Key_Backspace) { goBack(); event.accepted = true }
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge
        VerticalScrollDecorator {}

        Column {
            id: col
            width: parent.width

            CompactHeader { title: qsTr("Settings"); description: qsTr("Up/Down move · Left/Right or OK change") }

            KeyButton {
                id: first
                text: qsTr("Country")
                value: "‹ " + String(Store.settings.country).toUpperCase() + " ›"
                description: qsTr("For search results and Top Podcasts")
                onActivated: stepRight()
                onStepRight: Store.setSetting("country", page.step(page.countries, Store.settings.country, 1))
                onStepLeft: Store.setSetting("country", page.step(page.countries, Store.settings.country, -1))
                KeyNavigation.down: backBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(first)
            }
            KeyButton {
                id: backBtn
                text: qsTr("Skip back (Left)")
                value: "‹ " + Store.settings.skipBack + " s ›"
                onActivated: stepRight()
                onStepRight: Store.setSetting("skipBack", page.step(page.backSteps, Store.settings.skipBack, 1))
                onStepLeft: Store.setSetting("skipBack", page.step(page.backSteps, Store.settings.skipBack, -1))
                KeyNavigation.up: first; KeyNavigation.down: fwdBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(backBtn)
            }
            KeyButton {
                id: fwdBtn
                text: qsTr("Skip forward (Right)")
                value: "‹ " + Store.settings.skipForward + " s ›"
                onActivated: stepRight()
                onStepRight: Store.setSetting("skipForward", page.step(page.fwdSteps, Store.settings.skipForward, 1))
                onStepLeft: Store.setSetting("skipForward", page.step(page.fwdSteps, Store.settings.skipForward, -1))
                KeyNavigation.up: backBtn; KeyNavigation.down: speedBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(fwdBtn)
            }
            KeyButton {
                id: speedBtn
                text: qsTr("Playback speed")
                value: "‹ " + (Math.round(Player.speed * 100) / 100) + "× ›"
                description: qsTr("Also on key 7 in the player")
                onActivated: Player.cycleSpeed()
                onStepRight: Player.cycleSpeed()
                onStepLeft: Store.setSetting("speed", page.step(Player.speeds, Player.speed, -1))
                KeyNavigation.up: fwdBtn; KeyNavigation.down: locBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(speedBtn)
            }
            KeyButton {
                id: locBtn
                text: qsTr("Save downloads to")
                value: Store.locations.length > 1 ? "‹ ›" : ""
                description: Store.locationLabel(Store.settings.location)
                onActivated: page.stepLocation(1)
                onStepRight: page.stepLocation(1)
                onStepLeft: page.stepLocation(-1)
                KeyNavigation.up: speedBtn; KeyNavigation.down: refreshBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(locBtn)
            }
            KeyButton {
                id: refreshBtn
                text: qsTr("Check feeds at start")
                value: Store.settings.refreshOnStart ? qsTr("On") : qsTr("Off")
                description: qsTr("Looks for new episodes when the app opens")
                onActivated: Store.setSetting("refreshOnStart", !Store.settings.refreshOnStart)
                onStepLeft: activated(); onStepRight: activated()
                KeyNavigation.up: locBtn; KeyNavigation.down: delBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(refreshBtn)
            }
            KeyButton {
                id: delBtn
                text: qsTr("Delete downloads when played")
                value: Store.settings.deleteWhenPlayed ? qsTr("On") : qsTr("Off")
                description: qsTr("Frees space automatically after an episode finishes")
                onActivated: Store.setSetting("deleteWhenPlayed", !Store.settings.deleteWhenPlayed)
                onStepLeft: activated(); onStepRight: activated()
                KeyNavigation.up: refreshBtn; KeyNavigation.down: keyTestBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(delBtn)
            }
            KeyButton {
                id: keyTestBtn
                text: qsTr("Key tester")
                description: qsTr("Shows what each phone key sends — handy if a key doesn't work")
                onActivated: pageStack.push(Qt.resolvedUrl("KeyTestPage.qml"))
                KeyNavigation.up: delBtn; KeyNavigation.down: logBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(keyTestBtn)
            }
            KeyButton {
                id: logBtn
                text: qsTr("Stream log")
                description: qsTr("What happened while streaming — useful if an episode stops")
                onActivated: Store.call("stream_log", [], function (t) {
                    pageStack.push(Qt.resolvedUrl("TextPage.qml"), { title: qsTr("Stream log"), text: t || qsTr("Nothing yet") })
                })
                KeyNavigation.up: keyTestBtn; KeyNavigation.down: doneBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(logBtn)
            }
            KeyButton {
                id: doneBtn
                text: qsTr("Done")
                onActivated: pageStack.pop()
                onStepLeft: pageStack.pop()
                KeyNavigation.up: logBtn
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(doneBtn)
            }

            Item { width: 1; height: Theme.paddingLarge }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Pod8020 0.1.10 · made for the Commodore Callback 8020\n\nIn lists: Up/Down move · OK or Right opens · Left goes back · * and # page up/down · 1 top · 0 Now Playing\nOn episodes: 5 play · 3 download · 6 Up Next · 9 played · 7 delete download\n\nSearch uses the Apple Podcasts directory; any RSS feed link also works.")
            }
        }
    }
}
