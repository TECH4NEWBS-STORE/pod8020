pragma Singleton
import QtQuick 2.0

// Formatting helpers.
QtObject {

    function fmtTime(sec) {
        sec = Math.max(0, Math.floor(sec || 0))
        var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60
        return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (s < 10 ? "0" : "") + s
    }
    function fmtLength(sec) {
        if (!sec) return ""
        var m = Math.round(sec / 60)
        if (m < 60) return m + " min"
        return Math.floor(m / 60) + " h " + (m % 60 ? (m % 60) + " min" : "")
    }
    function fmtDate(epoch) {
        if (!epoch) return ""
        var d = new Date(epoch * 1000), now = new Date()
        var days = Math.floor((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
        if (days === 0) return qsTr("Today")
        if (days === 1) return qsTr("Yesterday")
        if (days > 1 && days < 7) return qsTr("%1 days ago").arg(days)
        return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    function fmtSize(bytes) {
        if (!bytes || bytes < 1024) return ""
        if (bytes < 1048576) return Math.round(bytes / 1024) + " KB"
        if (bytes < 1073741824) return Math.round(bytes / 1048576) + " MB"
        return (bytes / 1073741824).toFixed(1) + " GB"
    }
}
