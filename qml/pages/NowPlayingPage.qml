import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    readonly property bool isNowPlaying: true
    allowedOrientations: Orientation.Portrait
    focus: true

    property bool _seeking: false
    property bool _swallowRelease: false
    property bool showHelp: false
    property string flash: ""
    readonly property int skipBack: Store.settings.skipBack || 10
    readonly property int skipForward: Store.settings.skipForward || 30
    readonly property var ep: Player.current

    onStatusChanged: if (status === PageStatus.Active) keyCatcher.forceActiveFocus()

    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: if (page.status === PageStatus.Active && !pageStack.busy && pageStack.currentPage === page) pageStack.pop()
    }

    function showFlash(t) { flash = t; flashTimer.restart() }
    Timer { id: flashTimer; interval: 1100; onTriggered: page.flash = "" }

    function back()    { Player.skip(-skipBack); showFlash("−" + skipBack + "s") }
    function forward() { Player.skip(skipForward); showFlash("+" + skipForward + "s") }
    function speedText(s) { return (Math.round(s * 100) / 100) + "×" }

    // All key handling lives on this invisible item, which always keeps focus,
    // so OK can never "click" a touch button by accident.
    Item {
        id: keyCatcher
        focus: true

        Keys.onPressed: {
            var k = event.key
            event.accepted = true
            if (page.showHelp) { if (!event.isAutoRepeat) { page.showHelp = false; page._swallowRelease = true } return }
            if (k === Qt.Key_Right || k === Qt.Key_Left) {
                if (event.isAutoRepeat) {           // hold = scrub
                    page._seeking = true
                    Player.skip(k === Qt.Key_Right ? 5 : -5)
                    page.showFlash(Util.fmtTime(Player.position / 1000))
                }
            }
            else if (event.isAutoRepeat) { return }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Select
                     || k === Qt.Key_Space || k === Qt.Key_5 || k === Qt.Key_MediaTogglePlayPause
                     || k === Qt.Key_MediaPlay || k === Qt.Key_MediaPause) Player.toggle()
            else if (k === Qt.Key_MediaNext) page.forward()
            else if (k === Qt.Key_MediaPrevious) page.back()
            else if (k === Qt.Key_NumberSign || k === Qt.Key_Asterisk) page.showHelp = true
            else if (k === Qt.Key_Up || k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace) { /* on release */ }
            else if (k === Qt.Key_Down || k === Qt.Key_2) pageStack.push(Qt.resolvedUrl("UpNextPage.qml"))
            else if (k === Qt.Key_4) { Player.skip(-60); page.showFlash("−1 min") }
            else if (k === Qt.Key_6) { Player.skip(60); page.showFlash("+1 min") }
            else if (k === Qt.Key_1) { Player.seek(0); page.showFlash(qsTr("Start")) }
            else if (k === Qt.Key_3) {
                if (Player.upNext.length > 0) { if (page.ep) Store.setPlayed(page.ep, true); Player.playNextInQueue(); page.showFlash(qsTr("Next episode")) }
                else page.showFlash(qsTr("Up Next is empty"))
            }
            else if (k === Qt.Key_7) page.showFlash(qsTr("Speed %1").arg(page.speedText(Player.cycleSpeed())))
            else if (k === Qt.Key_9) page.showFlash(Player.cycleSleep())
            else if (k === Qt.Key_8 && page.ep)
                pageStack.push(Qt.resolvedUrl("EpisodePage.qml"), { episode: page.ep })
            else if (k === Qt.Key_0) { /* already here */ }
            else event.accepted = false
        }
        Keys.onReleased: {
            var k = event.key
            if (page._swallowRelease) { if (!event.isAutoRepeat) page._swallowRelease = false; event.accepted = true; return }
            if ((k === Qt.Key_Right || k === Qt.Key_Left) && !event.isAutoRepeat) {
                if (!page._seeking) { if (k === Qt.Key_Right) page.forward(); else page.back() }
                page._seeking = false
                event.accepted = true
            } else if ((k === Qt.Key_Up || k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace)
                       && !event.isAutoRepeat) {
                event.accepted = true
                page.goBack()
            }
        }
    }

    // Artwork takes whatever height is left once the text and controls are placed.
    readonly property real otherHeight: titleLbl.height + subLbl.height + progressItem.height + controls.height
                                        + controlsGap.height + col.spacing * 5
    readonly property real coverSize: Math.max(Theme.itemSizeLarge,
                                               Math.min(width - Theme.horizontalPageMargin * 2,
                                                        height - hint.height - otherHeight - Theme.paddingLarge * 2))

    Column {
        id: col
        width: parent.width
        spacing: Theme.paddingMedium
        // centred in the space above the key hint
        y: Math.max(Theme.paddingMedium, (page.height - hint.height - Theme.paddingMedium - height) / 2)

        Item {
            width: parent.width
            height: page.coverSize
            Rectangle {
                anchors.centerIn: parent
                width: page.coverSize; height: width
                color: Theme.rgba(Theme.primaryColor, 0.08)
                Image {
                    anchors.centerIn: parent
                    source: "image://theme/icon-l-music?" + Theme.secondaryColor
                    visible: art.status !== Image.Ready
                }
            }
            Image {
                id: art
                anchors.centerIn: parent
                width: page.coverSize; height: width
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize.width: width
                sourceSize.height: height
                source: Store.artFor(page.ep)
            }
            Rectangle {
                anchors.centerIn: parent
                visible: page.flash.length > 0
                width: flashLabel.width + Theme.paddingLarge * 2
                height: flashLabel.height + Theme.paddingMedium * 2
                radius: Theme.paddingSmall
                color: Theme.rgba(Theme.highlightDimmerColor, 0.9)
                Label { id: flashLabel; anchors.centerIn: parent; text: page.flash; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeLarge }
            }
            BusyIndicator {
                anchors.centerIn: parent
                size: BusyIndicatorSize.Medium
                running: Player.buffering && page.flash.length === 0
            }
        }

        Label {
            id: titleLbl
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            text: page.ep ? page.ep.title : qsTr("Nothing playing")
            font.pixelSize: Theme.fontSizeMedium
            color: Theme.highlightColor
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Label {
            id: subLbl
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            text: page.ep ? page.ep.podcastTitle + (Player.isLocal ? qsTr(" · on phone") : qsTr(" · streaming")) : ""
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryHighlightColor
            horizontalAlignment: Text.AlignHCenter
            truncationMode: TruncationMode.Fade
        }

        // Progress (tap to seek)
        Item {
            id: progressItem
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            height: Theme.itemSizeExtraSmall
            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -Theme.paddingMedium
                width: parent.width; height: Theme.paddingSmall
                radius: height / 2
                color: Theme.rgba(Theme.primaryColor, 0.2)
                Rectangle {
                    height: parent.height; radius: parent.radius
                    width: Player.duration > 0 ? parent.width * Math.min(1, Player.position / Player.duration) : 0
                    color: Theme.highlightColor
                }
            }
            Label {
                anchors { left: parent.left; top: track.bottom; topMargin: Theme.paddingSmall }
                text: Util.fmtTime(Player.position / 1000)
                font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor
            }
            Label {
                anchors { horizontalCenter: parent.horizontalCenter; top: track.bottom; topMargin: Theme.paddingSmall }
                text: [Math.abs(Player.speed - 1) > 0.01 ? page.speedText(Player.speed) : "",
                       Player.sleepLeft !== 0 ? (Player.sleepLeft > 0 ? qsTr("sleep %1").arg(Util.fmtTime(Player.sleepLeft)) : qsTr("sleep at end")) : ""]
                      .filter(function (x) { return x }).join("  ")
                font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.highlightColor
            }
            Label {
                anchors { right: parent.right; top: track.bottom; topMargin: Theme.paddingSmall }
                text: "−" + Util.fmtTime(Math.max(0, Player.duration - Player.position) / 1000)
                font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor
            }
            MouseArea {
                anchors.fill: parent
                onClicked: if (Player.duration > 0) Player.seek(Player.duration * mouse.x / width)
            }
        }

        Row {
            id: controls
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.paddingLarge
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                iconSource: "image://theme/icon-m-previous"
                onClicked: { page.back(); keyCatcher.forceActiveFocus() }
                Label { anchors { top: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        text: page.skipBack + "s"; font.pixelSize: Theme.fontSizeTiny; color: Theme.secondaryColor }
            }
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                large: true
                iconSource: Player.playing ? "image://theme/icon-l-pause" : "image://theme/icon-l-play"
                onClicked: { Player.toggle(); keyCatcher.forceActiveFocus() }
            }
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                iconSource: "image://theme/icon-m-next"
                onClicked: { page.forward(); keyCatcher.forceActiveFocus() }
                Label { anchors { top: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        text: page.skipForward + "s"; font.pixelSize: Theme.fontSizeTiny; color: Theme.secondaryColor }
            }
        }
        Item { id: controlsGap; width: 1; height: Theme.fontSizeTiny }
    }

    Label {
        anchors { top: col.top; horizontalCenter: parent.horizontalCenter }
        width: page.coverSize
        visible: Player.lastError.length > 0
        text: Player.waitingCopy ? qsTr("Getting the whole episode first… %1%").arg(Player.copyPercent)
              : Player.reconnecting ? qsTr("Connection problem, trying again…") : qsTr("Playback error: %1").arg(Player.lastError)
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Player.waitingCopy ? Theme.highlightColor : Theme.errorColor
        horizontalAlignment: Text.AlignHCenter
        Rectangle { anchors.fill: parent; anchors.margins: -Theme.paddingSmall; z: -1; color: Theme.rgba("black", 0.8) }
    }

    Column {
        id: hint
        anchors { bottom: parent.bottom; bottomMargin: Theme.paddingMedium; horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingSmall
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeTiny
            color: Theme.secondaryColor
            text: qsTr("# all keys · Down Up Next · Up back")
        }
    }

    // Full key help, toggled with # or * (any key closes it)
    Rectangle {
        anchors.fill: parent
        visible: page.showHelp
        color: Theme.rgba("black", 0.88)
        MouseArea { anchors.fill: parent; onClicked: page.showHelp = false }
        Column {
            anchors.centerIn: parent
            width: parent.width - 2 * Theme.horizontalPageMargin
            spacing: Theme.paddingSmall
            Label { text: qsTr("Player keys"); color: Theme.highlightColor; font.pixelSize: Theme.fontSizeLarge }
            Repeater {
                model: [
                    [qsTr("OK / 5"), qsTr("Play / pause")],
                    [qsTr("Left / Right"), qsTr("Back %1 s / forward %2 s").arg(page.skipBack).arg(page.skipForward)],
                    [qsTr("Hold Left/Right"), qsTr("Rewind / fast-forward")],
                    [qsTr("4 / 6"), qsTr("Back / forward 1 minute")],
                    [qsTr("1"), qsTr("Jump to the start")],
                    [qsTr("3"), qsTr("Next episode in Up Next")],
                    [qsTr("7"), qsTr("Playback speed")],
                    [qsTr("9"), qsTr("Sleep timer")],
                    [qsTr("8"), qsTr("Episode details & notes")],
                    [qsTr("Down / 2"), qsTr("Up Next queue")],
                    [qsTr("Up"), qsTr("Back to browsing")]
                ]
                delegate: Row {
                    width: parent.width
                    spacing: Theme.paddingMedium
                    Label { id: keyLbl; width: parent.width * 0.36; text: modelData[0]; color: Theme.highlightColor
                            font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.Wrap }
                    Label { width: parent.width - keyLbl.width - parent.spacing; text: modelData[1]
                            font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.Wrap }
                }
            }
        }
    }
}
