import QtQuick 2.0
import Sailfish.Silica 1.0
import "components"
import "pages"

ApplicationWindow {
    id: app
    initialPage: Component { HomePage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: Orientation.Portrait

    // Touch the singletons so the Python backend starts right away.
    Component.onCompleted: { Store.ready; Player.current }
    Component.onDestruction: { Player.save(); Store.flush() }

    // Lock screen / headset controls; skipped quietly if Amber.Mpris is missing.
    Loader { source: "components/MprisBridge.qml"; asynchronous: true }
    Loader { source: "components/KeepAwake.qml"; asynchronous: true }
}
