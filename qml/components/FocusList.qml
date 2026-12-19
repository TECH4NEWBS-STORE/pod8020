import QtQuick 2.0
import Sailfish.Silica 1.0

// A list built for the keypad: big focus bar, wrap-around D-pad movement,
// * / # page jumps, 1 = top, 0 = Now Playing, and on 2-9 either T9 letter
// jumps (t9Enabled) or page-specific shortcuts (digitPressed).
SilicaListView {
    id: list

    property string textRole: "title"
    property bool t9Enabled: true
    property bool wrap: true
    // Home screen: leave the Back key alone so Sailfish closes the app with it.
    property bool backToSystem: false
    property int pageStep: Math.max(1, Math.floor(height / Theme.itemSizeSmall) - 1)

    signal activated(int index)
    signal backRequested()
    signal nowPlayingRequested()
    signal upAtTop()
    signal nearEnd()
    signal digitPressed(int digit)

    focus: true
    clip: true
    currentIndex: 0
    highlightFollowsCurrentItem: true
    highlightMoveDuration: 70
    highlightResizeDuration: 0
    highlightRangeMode: ListView.ApplyRange
    preferredHighlightBegin: height * 0.25
    preferredHighlightEnd: height * 0.75
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: height

    highlight: Rectangle {
        width: list.width
        color: Theme.highlightBackgroundColor
        opacity: list.activeFocus ? 0.5 : 0.2
    }

    VerticalScrollDecorator { flickable: list }

    onCurrentIndexChanged: {
        if (count > 0 && currentIndex >= count - 15) nearEnd()
    }

    function isSystemBack(k) {
        return backToSystem && (k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace)
    }

    function move(delta, allowWrap) {
        if (count === 0) return
        var i = currentIndex + delta
        if (i < 0) {
            if (currentIndex === 0 && delta === -1 && !wrap) { upAtTop(); return }
            i = (allowWrap && wrap && currentIndex === 0) ? count - 1 : 0
        } else if (i >= count) {
            i = (allowWrap && wrap && currentIndex === count - 1) ? 0 : count - 1
        }
        currentIndex = i
    }

    // ----- T9 letter jump -----
    readonly property var _t9: ({ "2": "abc", "3": "def", "4": "ghi", "5": "jkl",
                                   "6": "mno", "7": "pqrs", "8": "tuv", "9": "wxyz" })
    property string _lastDigit: ""
    property int _letterIdx: 0

    Timer { id: t9Timer; interval: 1200 }

    function _norm(s) {
        s = String(s || "").toLowerCase()
        if (s.indexOf("the ") === 0) s = s.substring(4)
        return s.replace(/^[^a-z0-9]+/, "")
    }

    function t9Jump(d) {
        if (!model || count === 0) return
        if (d === _lastDigit && t9Timer.running) _letterIdx = (_letterIdx + 1) % _t9[d].length
        else { _lastDigit = d; _letterIdx = 0 }
        t9Timer.restart()
        var letter = _t9[d].charAt(_letterIdx)
        var best = -1, after = -1
        for (var i = 0; i < count; i++) {
            var item = model.get ? model.get(i) : model[i]
            var c = _norm(item[textRole]).charAt(0)
            if (c === letter) { best = i; break }
            if (after < 0 && c > letter) after = i
        }
        if (best < 0) best = after >= 0 ? after : count - 1
        currentIndex = best
        positionViewAtIndex(best, ListView.Center)
        letterPopup.text = letter.toUpperCase()
        letterPopup.opacity = 1
        popupTimer.restart()
    }

    Rectangle {
        id: letterPopupBg
        parent: list
        anchors.centerIn: parent
        width: Theme.itemSizeHuge; height: width; radius: Theme.paddingLarge
        color: Theme.rgba(Theme.highlightDimmerColor, 0.9)
        opacity: letterPopup.opacity
        visible: opacity > 0
        z: 100
        Label {
            id: letterPopup
            anchors.centerIn: parent
            font.pixelSize: Theme.fontSizeHuge * 1.4
            font.bold: true
            color: Theme.highlightColor
            opacity: 0
            Behavior on opacity { FadeAnimation {} }
        }
    }
    Timer { id: popupTimer; interval: 700; onTriggered: letterPopup.opacity = 0 }

    Keys.onReleased: {
        var k = event.key
        if (isSystemBack(k)) { event.accepted = false; return }
        if (event.isAutoRepeat) return
        if (k === Qt.Key_Left || k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace) {
            event.accepted = true
            backRequested()
        }
    }

    Keys.onPressed: {
        var k = event.key
        if (isSystemBack(k)) { event.accepted = false; return }
        if (k === Qt.Key_Down) move(1, !event.isAutoRepeat)
        else if (k === Qt.Key_Up) move(-1, !event.isAutoRepeat)
        else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Select
                 || k === Qt.Key_Right || k === Qt.Key_Space) {
            if (event.isAutoRepeat) { event.accepted = true; return }
            if (count > 0) activated(currentIndex)
        }
        else if (k === Qt.Key_Left || k === Qt.Key_Escape || k === Qt.Key_Back
                 || k === Qt.Key_Backspace) {
            // handled on release (see below) so we never act twice with the system's own back
        }
        else if (k === Qt.Key_Asterisk || k === Qt.Key_PageUp) move(-pageStep, false)
        else if (k === Qt.Key_NumberSign || k === Qt.Key_PageDown) move(pageStep, false)
        else if (k === Qt.Key_1 || k === Qt.Key_Home) { if (count > 0) { currentIndex = 0; positionViewAtBeginning() } }
        else if (k === Qt.Key_End) { if (count > 0) currentIndex = count - 1 }
        else if (k === Qt.Key_0) nowPlayingRequested()
        else if (k >= Qt.Key_2 && k <= Qt.Key_9) {
            if (event.isAutoRepeat) { event.accepted = true; return }
            if (t9Enabled) t9Jump(String(k - Qt.Key_0)); else digitPressed(k - Qt.Key_0)
        }
        else { event.accepted = false; return }
        event.accepted = true
    }
}
