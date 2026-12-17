import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

ListPage {
    id: page
    title: qsTr("Subscriptions")
    description: Store.subs.length > 0 ? qsTr("OK open · 2–9 jump to letter") : ""
    emptyText: qsTr("No subscriptions yet")
    emptyHint: qsTr("Use Search or Top Podcasts on the home screen")
    t9Enabled: true

    function build() {
        var keep = list.currentIndex >= 0 && list.currentIndex < items.count ? items.get(list.currentIndex).itemId : ""
        items.clear()
        var s = Store.subs
        for (var i = 0; i < s.length; i++) {
            var p = s[i]
            var bits = []
            if (p.latest) bits.push(qsTr("Latest %1").arg(Util.fmtDate(p.latest)))
            if (p.author) bits.push(p.author)
            addRow({ kind: "podcast", itemId: p.id, title: p.title, subtitle: bits.join(" · "),
                     art: p.art ? "file://" + p.art : (p.artwork || p.image || ""),
                     chip: p.newCount > 0 ? qsTr("%1 new").arg(p.newCount) : "", chipColor: Theme.highlightColor })
        }
        var idx = keep ? indexOfId(keep) : -1
        list.currentIndex = idx >= 0 ? idx : 0
    }
    Component.onCompleted: build()
    Connections { target: Store; onSubscriptionsUpdated: page.build() }

    onActivated: {
        var p = Store.subById(item.itemId)
        if (p) pageStack.push(Qt.resolvedUrl("PodcastPage.qml"), { info: p })
    }
}
