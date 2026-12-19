import QtQuick 2.0
import Sailfish.Silica 1.0
import "."

// Base for every browsing screen: compact header, optional banner, keypad list,
// now-playing strip and toast messages.
Page {
    id: page

    property alias title: header.title
    property alias description: header.description
    property alias list: focusList
    property alias header: header
    property alias items: itemsModel
    property alias banner: bannerLoader.sourceComponent
    property alias bannerItem: bannerLoader.item
    property bool loading: false
    property string errorText: ""
    property string emptyText: qsTr("Nothing here")
    property string emptyHint: ""
    property bool showThumbs: true
    property bool t9Enabled: true
    property bool backToSystem: false    // set on the home screen: Back closes the app
    property bool showHeader: true

    signal activated(int index, var item)
    signal digitPressed(int digit)
    signal nearEnd()

    allowedOrientations: Orientation.Portrait

    // Every row gets every role (ListModel needs a fixed schema).
    function rowData(o) {
        return {
            kind: o.kind || "", itemId: o.itemId !== undefined ? String(o.itemId) : "",
            title: o.title || "", subtitle: o.subtitle || "", chip: o.chip || "",
            chipColor: o.chipColor ? String(o.chipColor) : "", art: o.art || "", icon: o.icon || "",
            dim: !!o.dim, progress: o.progress !== undefined ? o.progress : -1
        }
    }
    function addRow(o) { itemsModel.append(rowData(o)) }
    function setRow(i, o) { itemsModel.set(i, rowData(o)) }
    function indexOfId(id) {
        for (var i = 0; i < itemsModel.count; i++) if (itemsModel.get(i).itemId === id) return i
        return -1
    }

    function fail(msg) {
        loading = false
        errorText = msg
    }

    // Back that cooperates with Sailfish's own back key: wait a moment and only
    // pop if the system hasn't already started leaving this page.
    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: {
            if (page.status === PageStatus.Active && !pageStack.busy
                    && pageStack.currentPage === page && pageStack.depth > 1)
                pageStack.pop()
        }
    }

    function openNowPlaying() {
        if (!Player.current) { toast(qsTr("Nothing playing yet")); return }
        var existing = pageStack.find(function (p) { return p.isNowPlaying === true })
        if (existing) pageStack.pop(existing)
        else pageStack.push(Qt.resolvedUrl("../pages/NowPlayingPage.qml"))
    }

    onStatusChanged: {
        if (status === PageStatus.Active && !(bannerItem && bannerItem.activeFocus)) focusList.forceActiveFocus()
    }

    ListModel { id: itemsModel }

    CompactHeader {
        id: header
        visible: page.showHeader
        height: visible ? implicitHeight : 0
        busy: page.loading && itemsModel.count > 0
    }

    Loader {
        id: bannerLoader
        anchors { top: header.visible ? header.bottom : parent.top; left: parent.left; right: parent.right }
        height: item ? item.implicitHeight : 0
    }

    FocusList {
        id: focusList
        anchors {
            top: bannerLoader.bottom; bottom: mini.top
            left: parent.left; right: parent.right
        }
        model: itemsModel
        t9Enabled: page.t9Enabled
        backToSystem: page.backToSystem
        delegate: RowDelegate { showThumb: page.showThumbs }
        onActivated: page.activated(index, itemsModel.get(index))
        onBackRequested: page.goBack()
        onNowPlayingRequested: page.openNowPlaying()
        onNearEnd: page.nearEnd()
        onDigitPressed: page.digitPressed(digit)

        ViewPlaceholder {
            enabled: focusList.count === 0 && !page.loading
            text: page.errorText.length > 0 ? page.errorText : page.emptyText
            hintText: page.errorText.length > 0 ? qsTr("Press Left to go back") : page.emptyHint
        }
    }

    BusyIndicator {
        anchors.centerIn: focusList
        size: BusyIndicatorSize.Large
        running: page.loading && itemsModel.count === 0
    }

    Rectangle {
        id: toastItem
        function show(t) { toastLabel.text = t; opacity = 1; toastTimer.restart() }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: mini.top; bottomMargin: Theme.paddingLarge }
        width: toastLabel.width + Theme.paddingLarge * 2
        height: toastLabel.height + Theme.paddingMedium * 2
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightDimmerColor, 0.95)
        opacity: 0
        visible: opacity > 0
        z: 50
        Behavior on opacity { FadeAnimation {} }
        Label { id: toastLabel; anchors.centerIn: parent; width: Math.min(implicitWidth, page.width - Theme.paddingLarge * 4)
                wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
        Timer { id: toastTimer; interval: 2600; onTriggered: toastItem.opacity = 0 }
    }

    function toast(t) { toastItem.show(t) }
    Connections {
        target: Store
        onMessage: if (page.status === PageStatus.Active) page.toast(text)
    }

    MiniPlayer {
        id: mini
        anchors.bottom: parent.bottom
        onOpen: page.openNowPlaying()
    }
}
