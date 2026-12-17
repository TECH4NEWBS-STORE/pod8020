import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// One podcast: subscribe / unsubscribe, about, and its episodes.
EpisodeListPage {
    id: page

    property var info          // {url, title, author, artwork} or a subscription
    property var podcast: null // parsed channel info from the feed
    readonly property bool subscribed: Store.isSubscribed(info.url)
    property bool _busySub: false

    showHeader: false
    showArt: false
    emptyText: loading ? "" : qsTr("No episodes")
    leading: [
        { itemId: "sub", icon: subscribed ? "image://theme/icon-m-acknowledge" : "image://theme/icon-m-add",
          title: _busySub ? qsTr("Working…") : subscribed ? qsTr("Subscribed") : qsTr("Subscribe"),
          subtitle: subscribed ? qsTr("OK to unsubscribe") : qsTr("Add to your podcasts"),
          chip: "" },
        { itemId: "about", icon: "image://theme/icon-m-about", title: qsTr("About this podcast"),
          subtitle: episodes.length > 0 ? qsTr("%1 episodes · keys: 5 play · 3 download").arg(episodes.length) : "" }
    ]

    banner: Component {
        Item {
            width: page.width
            implicitHeight: Theme.itemSizeLarge + Theme.paddingMedium * 2
            Rectangle {
                id: frame
                x: Theme.horizontalPageMargin; y: Theme.paddingMedium
                width: Theme.itemSizeLarge; height: width
                color: Theme.rgba(Theme.primaryColor, 0.08)
                Image {
                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: width; sourceSize.height: height
                    source: page.artUrl()
                }
            }
            Column {
                anchors { left: frame.right; leftMargin: Theme.paddingMedium; right: parent.right
                          rightMargin: Theme.horizontalPageMargin; verticalCenter: frame.verticalCenter }
                Label {
                    width: parent.width
                    text: (page.podcast && page.podcast.title) || page.info.title || ""
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.highlightColor
                    wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    text: (page.podcast && page.podcast.author) || page.info.author || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: page.loading ? qsTr("Loading feed…") : page.errorText
                    visible: text.length > 0
                    font.pixelSize: Theme.fontSizeTiny
                    color: page.errorText ? Theme.errorColor : Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rgba(Theme.highlightColor, 0.3) }
        }
    }

    function artUrl() {
        var s = Store.subById(info.id || "")
        if (s && s.art) return "file://" + s.art
        return info.artwork || info.image || (podcast && podcast.image) || ""
    }

    function show(d) {
        podcast = d.podcast
        // Keep the podcast's artwork with each episode so lists and the player can show it.
        var eps = d.episodes
        for (var i = 0; i < eps.length; i++) eps[i].podcastArt = info.artwork || d.podcast.image || ""
        episodes = eps
        rebuild()
        if (list.currentIndex < leading.length && episodes.length > 0 && subscribed) list.currentIndex = leading.length
    }

    function load() {
        loading = true
        errorText = ""
        Store.call("cached_feed", [info.url], function (d) { if (d && page.episodes.length === 0) page.show(d) },
                   function () {})
        Store.call("fetch_feed", [info.url, { artwork: info.artwork || "" }], function (d) {
            page.loading = false
            page.show(d)
            if (d.podcast && page.subscribed) Store.markSeen(d.podcast.id)
        }, function (e) {
            page.loading = false
            page.errorText = e
            if (page.episodes.length === 0) page.toast(e)
        })
    }

    Component.onCompleted: { rebuild(); load() }

    onActionActivated: {
        if (id === "sub") {
            if (_busySub) return
            if (subscribed) {
                var s = null
                for (var i = 0; i < Store.subs.length; i++) if (Store.subs[i].url === info.url) s = Store.subs[i]
                pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"), {
                    question: qsTr("Unsubscribe?"), detail: info.title, yesText: qsTr("Unsubscribe"),
                    yesAction: function () { Store.unsubscribe(s.id, s.title) } })
            } else {
                _busySub = true
                Store.subscribe({ url: info.url, title: (podcast && podcast.title) || info.title,
                                  author: (podcast && podcast.author) || info.author || "",
                                  artwork: info.artwork || "" }, function () { page._busySub = false })
                subTimeout.start()
            }
        } else if (id === "about") {
            var p = podcast || {}
            pageStack.push(Qt.resolvedUrl("TextPage.qml"), {
                title: p.title || info.title,
                text: (p.author ? p.author + "\n\n" : "") + (p.desc || qsTr("No description.")) +
                      "\n\n" + qsTr("Feed: %1").arg(info.url) })
        }
    }
    Timer { id: subTimeout; interval: 30000; onTriggered: page._busySub = false }
}
