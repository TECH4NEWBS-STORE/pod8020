import QtQuick 2.0
import Sailfish.Silica 1.0
import "."

// One row in a FocusList. Model roles: kind, itemId, title, subtitle, chip (short status
// text on the right), chipColor, art, icon, dim, progress (0..1, or -1 for none).
ListItem {
    id: row

    property bool showThumb: true
    readonly property bool isCurrent: ListView.isCurrentItem
    readonly property bool isAction: model.kind === "action" || model.kind === "nav"
    readonly property bool isPlaying: model.kind === "episode" && Player.current !== null
                                      && Player.current.key === model.itemId

    width: ListView.view ? ListView.view.width : 0
    contentHeight: Theme.itemSizeSmall

    onClicked: {
        ListView.view.currentIndex = index
        ListView.view.forceActiveFocus()
        ListView.view.activated(index)
    }

    // Strong left accent so the focused row is obvious at a glance.
    Rectangle {
        width: Theme.paddingSmall
        height: parent.height
        color: Theme.highlightColor
        visible: row.isCurrent
    }

    Item {
        id: thumb
        visible: row.showThumb && !(model.kind === "episode" && !model.art)
        x: Theme.paddingLarge
        width: visible ? Theme.itemSizeSmall - Theme.paddingSmall * 2 : 0
        height: width
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.fill: parent
            color: Theme.rgba(Theme.primaryColor, 0.08)
            visible: cover.status !== Image.Ready && !model.icon
        }
        Image {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            source: model.icon ? model.icon + "?" + (row.isCurrent ? Theme.highlightColor : Theme.primaryColor)
                               : "image://theme/icon-m-music?" + Theme.secondaryColor
            sourceSize.width: Theme.iconSizeMedium
            sourceSize.height: Theme.iconSizeMedium
        }
        Image {
            id: cover
            anchors.fill: parent
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: width
            sourceSize.height: height
            source: model.art || ""
        }
    }

    Column {
        anchors {
            left: thumb.right
            leftMargin: thumb.visible ? Theme.paddingMedium : Theme.horizontalPageMargin - Theme.paddingLarge
            right: metaRow.left
            rightMargin: Theme.paddingSmall
            verticalCenter: parent.verticalCenter
        }
        opacity: model.dim && !row.isCurrent ? 0.6 : 1
        Label {
            width: parent.width
            text: model.title
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeMedium
            font.bold: row.isCurrent || row.isAction
            color: (row.isCurrent || row.highlighted || row.isPlaying) ? Theme.highlightColor : Theme.primaryColor
        }
        Label {
            width: parent.width
            text: model.subtitle
            visible: text.length > 0
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeExtraSmall
            color: (row.isCurrent || row.highlighted) ? Theme.secondaryHighlightColor : Theme.secondaryColor
        }
    }

    Row {
        id: metaRow
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
        spacing: Theme.paddingSmall
        PlayStateIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.isPlaying
            playing: Player.playing
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: model.chip || ""
            visible: text.length > 0
            font.pixelSize: Theme.fontSizeExtraSmall
            color: model.chipColor ? model.chipColor : Theme.secondaryColor
        }
    }

    // Listening progress along the bottom edge
    Rectangle {
        visible: model.progress !== undefined && model.progress > 0
        anchors { bottom: parent.bottom; left: parent.left; leftMargin: Theme.horizontalPageMargin }
        height: 2
        width: (parent.width - 2 * Theme.horizontalPageMargin) * Math.min(1, model.progress || 0)
        color: Theme.highlightColor
        opacity: 0.6
    }
}
