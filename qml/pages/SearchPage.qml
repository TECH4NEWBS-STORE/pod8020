import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "DirectoryList.js" as Dir

ListPage {
    id: page
    title: qsTr("Search Podcasts")
    description: bannerItem && bannerItem.activeFocus ? qsTr("Type · results appear · OK or Down to pick")
                                                      : qsTr("Up at the top to edit the search")
    emptyText: lastQuery.length > 0 ? qsTr("No podcasts found") : qsTr("Find a podcast")
    emptyHint: lastQuery.length > 0 ? "" : qsTr("Type a name or topic, or paste an RSS feed link")
    t9Enabled: false

    property string lastQuery: ""
    property var results: []
    property bool _jump: false

    banner: Component {
        SearchField {
            id: field
            width: page.width
            placeholderText: qsTr("Podcast name, topic or RSS URL")
            inputMethodHints: Qt.ImhNoPredictiveText
            EnterKey.iconSource: "image://theme/icon-m-search"
            EnterKey.onClicked: page.search(true)
            Keys.onReturnPressed: page.search(true)
            Keys.onEnterPressed: page.search(true)
            Keys.onDownPressed: if (page.items.count > 0) page.list.forceActiveFocus()
            Keys.onEscapePressed: pageStack.pop()
            Keys.onPressed: {
                var k = event.key
                // D-pad centre: different phones send different codes
                if (k === Qt.Key_Select || k === Qt.Key_Execute || k === Qt.Key_Go || k === Qt.Key_Enter
                        || k === Qt.Key_Return || k === Qt.Key_Search) {
                    event.accepted = true
                    if (!event.isAutoRepeat) page.search(true)
                } else if (text.length === 0 && (k === Qt.Key_Left || k === Qt.Key_Backspace || k === Qt.Key_Back)) {
                    // With an empty box, Left / Backspace / Back leave the page.
                    event.accepted = true
                    pageStack.pop()
                }
            }
            onTextChanged: autoSearch.restart()

            // Return/Enter swallowed by the text editor still ends up here.
            Connections {
                target: field._editor !== undefined ? field._editor : null
                ignoreUnknownSignals: true
                onAccepted: page.search(true)
            }
        }
    }

    // Results appear on their own shortly after typing stops.
    Timer {
        id: autoSearch
        interval: 1200
        onTriggered: {
            var q = page.bannerItem ? page.bannerItem.text.trim() : ""
            if (q.length >= 3 && q !== page.lastQuery && !page.loading) page.search(false)
        }
    }

    onStatusChanged: if (status === PageStatus.Active && items.count === 0 && bannerItem) bannerItem.forceActiveFocus()
    Connections { target: page.list; onUpAtTop: if (page.bannerItem) page.bannerItem.forceActiveFocus() }
    Component.onCompleted: list.wrap = false

    // jumpToResults: move the cursor into the results (OK pressed) or keep typing (auto search)
    function search(jumpToResults) {
        var q = bannerItem.text.trim()
        if (q.length === 0) return
        autoSearch.stop()
        if (q === lastQuery && loading) { if (jumpToResults) page._jump = true; return }
        if (q === lastQuery && items.count > 0) {
            if (jumpToResults) { list.currentIndex = 0; list.forceActiveFocus() }
            return
        }
        page._jump = jumpToResults
        lastQuery = q
        items.clear()
        errorText = ""
        loading = true
        Store.call("search", [q, Store.settings.country], function (r) {
            if (page.lastQuery !== q) return
            page.loading = false
            page.results = r
            page.fill()
            if (page.lastQuery !== q) return      // a newer search is on its way
            if (items.count > 0 && page._jump) { list.currentIndex = 0; list.forceActiveFocus() }
        }, page.fail)
    }
    function fill() {
        var keep = list.currentIndex
        items.clear()
        for (var i = 0; i < results.length; i++) addRow(Dir.row(results[i], Store.isSubscribed(results[i].url), Theme.highlightColor))
        list.currentIndex = Math.min(Math.max(0, keep), items.count - 1)
    }
    Connections { target: Store; onSubscriptionsUpdated: if (page.results.length) page.fill() }

    onActivated: pageStack.push(Qt.resolvedUrl("PodcastPage.qml"), { info: results[index] })
}
