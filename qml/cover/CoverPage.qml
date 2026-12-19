import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

CoverBackground {
    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        opacity: 0.35
        asynchronous: true
        source: Store.artFor(Player.current)
    }
    Column {
        anchors { left: parent.left; right: parent.right; margins: Theme.paddingLarge; verticalCenter: parent.verticalCenter; verticalCenterOffset: -Theme.paddingLarge }
        spacing: Theme.paddingSmall
        Label {
            width: parent.width
            text: Player.current ? Player.current.title : "Podcasts"
            color: Theme.highlightColor
            font.pixelSize: Theme.fontSizeMedium
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }
        Label {
            width: parent.width
            text: Player.current ? Player.current.podcastTitle : qsTr("Podcasts")
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
            horizontalAlignment: Text.AlignHCenter
        }
        Label {
            width: parent.width
            visible: Player.current !== null
            text: Util.fmtTime(Player.position / 1000) + " / " + Util.fmtTime(Player.duration / 1000)
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            horizontalAlignment: Text.AlignHCenter
        }
    }
    CoverActionList {
        enabled: Player.current !== null
        CoverAction {
            iconSource: Player.playing ? "image://theme/icon-cover-pause" : "image://theme/icon-cover-play"
            onTriggered: Player.toggle()
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-next"
            onTriggered: Player.skip(Store.settings.skipForward || 30)
        }
    }
}
