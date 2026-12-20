import QtQuick 2.0
import QtTest 1.0
import "app/components"

Item {
    id: root
    width: 480; height: 640

    // Stands in for Sailfish: counts Back events the app left alone.
    property int sysBack: 0
    Keys.onPressed: if (event.key === Qt.Key_Back) sysBack++
    Keys.onReleased: if (event.key === Qt.Key_Back) sysBack++

    Loader { id: appLoader; anchors.fill: parent; active: false; source: "app/harbour-pod8020.qml" }
    Loader { id: coverLoader; active: false; x: 0; y: 0; width: 234; height: 374; source: "app/cover/CoverPage.qml" }

    TestCase {
        id: tc
        name: "flow"
        when: windowShown

        property int shot: 0
        function tv(fn, t) { var e = 0; t = t || 5000; while (!fn() && e < t) { wait(100); e += 100 } verify(fn(), "timed out") }
        function snap(name) {
            wait(500)
            var done = false
            root.grabToImage(function (r) { r.saveToFile("/out/" + (++tc.shot < 10 ? "0" : "") + tc.shot + "-" + name + ".png"); done = true })
            tv(function () { return done }, 5000)
        }
        function ps() { return appLoader.item.pageStack }
        function cur() { return ps().currentPage }
        function log(msg) { console.warn("### " + msg + " | depth=" + ps().depth + " title=" + (cur().title || (cur().isNowPlaying ? "NowPlaying" : "?")) + " rows=" + (cur().items ? cur().items.count : "-")) }
        function waitLoaded(t) { tv(function () { return cur().loading === undefined || cur().loading === false }, t || 30000); wait(400) }
        function goHome() { var n = 0; while (ps().depth > 1 && n++ < 10) { keyClick(Qt.Key_Left); wait(300) } while (ps().depth > 1) ps().pop(); cur().list.forceActiveFocus() }
        function homeSelect(id) {
            goHome()
            var l = cur().list
            for (var i = 0; i < l.count; i++) if (cur().items.get(i).itemId === id) { l.currentIndex = i; break }
            keyClick(Qt.Key_Return); wait(300)
        }
        function type(s) { for (var i = 0; i < s.length; i++) keyClick(s.charAt(i)) }
        function selectId(id) { var l = cur().list; for (var i = 0; i < l.count; i++) if (cur().items.get(i).itemId === id) { l.currentIndex = i; return true } return false }

        function test_flow() {
            appLoader.active = true
            tv(function () { return appLoader.status === Loader.Ready && ps().depth === 1 }, 5000)
            tv(function () { return Store.ready }, 10000)
            wait(1500)
            log("home"); snap("home-empty")

            goHome(); root.sysBack = 0
            keyClick(Qt.Key_Back); wait(400)
            verify(root.sysBack === 2 && ps().depth === 1, "Back on home is left to the system")
            homeSelect("downloads"); root.sysBack = 0
            keyClick(Qt.Key_Back); wait(600)
            verify(root.sysBack === 0 && ps().depth === 1, "Back on a sub-page only goes home")

            homeSelect("top"); waitLoaded(); log("top"); snap("top")
            keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return); waitLoaded(); wait(1500); log("top podcast"); snap("top-podcast")

            homeSelect("search"); wait(300); log("search")
            // auto search: type and wait, focus should stay in the box
            type("darknet"); wait(400); snap("search-typing")
            tv(function () { return cur().items.count > 0 && !cur().loading }, 30000)
            console.warn("### auto search rows=" + cur().items.count + " listFocus=" + cur().list.activeFocus)
            wait(800); snap("search-auto")
            // OK (Select) jumps into the results
            keyClick(Qt.Key_Enter); wait(300)
            console.warn("### after Enter listFocus=" + cur().list.activeFocus)
            // new search with the centre key
            keyClick(Qt.Key_Up); wait(200)
            for (var b = 0; b < 7; b++) keyClick(Qt.Key_Backspace)
            type("retro computing"); keyClick(Qt.Key_Enter); waitLoaded(); wait(1500)
            console.warn("### enter search rows=" + cur().items.count + " first=" + (cur().items.count ? cur().items.get(0).title : "") + " listFocus=" + cur().list.activeFocus)
            log("search results"); snap("search-results")
            keyClick(Qt.Key_Return); waitLoaded(); wait(1500); log("podcast"); snap("podcast")

            // Subscribe (first row)
            cur().list.currentIndex = 0
            keyClick(Qt.Key_Return)
            tv(function () { return Store.subs.length === 1 }, 30000)
            wait(1500); log("subscribed"); snap("podcast-subscribed")

            // open an episode
            // choose the smallest episode so the download test is quick
            var eps = cur().episodes, best = 0
            for (var q = 0; q < eps.length; q++) if (eps[q].size > 100000 && (eps[best].size <= 100000 || eps[q].size < eps[best].size)) best = q
            console.warn("### downloading " + eps[best].title + " size " + eps[best].size)
            cur().list.currentIndex = cur().leading.length + best
            keyClick(Qt.Key_Return); wait(500); log("episode"); snap("episode")
            // download with key 3
            keyClick(Qt.Key_3); wait(700); snap("episode-downloading")
            tv(function () { return Store.savedList().length > 0 }, 120000)
            wait(500); snap("episode-saved")
            console.warn("### saved: " + JSON.stringify(Store.savedList()[0].path))

            // play from details
            selectId("play"); keyClick(Qt.Key_Return); wait(2500); log("nowplaying"); snap("nowplaying")
            console.warn("### player current=" + (Player.current ? Player.current.title : "none") + " local=" + Player.isLocal + " err=" + Player.lastError)
            keyClick(Qt.Key_7); wait(200); snap("nowplaying-speed")
            keyClick(Qt.Key_9); keyClick(Qt.Key_9); wait(200); snap("nowplaying-sleep")
            keyClick(Qt.Key_NumberSign); wait(200); snap("nowplaying-help"); keyClick(Qt.Key_5); wait(200)
            keyClick(Qt.Key_Up); wait(400); log("back from np")

            homeSelect("subs"); wait(300); log("subs"); snap("subscriptions")
            homeSelect("latest"); waitLoaded(); log("latest"); snap("latest")
            keyClick(Qt.Key_Down); keyClick(Qt.Key_6); wait(200); keyClick(Qt.Key_Down); keyClick(Qt.Key_6); wait(200); snap("latest-queued")
            // stream one that isn't saved. The test image can't play http, so this runs the retries.
            var lat = cur().episodes, un = null
            for (var u = 0; u < lat.length && !un; u++) if (!Store.isSaved(lat[u].key)) un = lat[u]
            Player.play(un)
            verify(!Player.isLocal, "plays as a stream")
            tv(function () { return Player.reconnecting || Player.waitingCopy }, 10000)
            homeSelect("upnext"); wait(300); log("upnext"); snap("upnext")
            homeSelect("downloads"); wait(800); log("downloads"); snap("downloads")
            homeSelect("continue"); wait(300); log("continue"); snap("continue")
            homeSelect("settings"); wait(300); log("settings"); snap("settings")
            keyClick(Qt.Key_Right); keyClick(Qt.Key_Down); keyClick(Qt.Key_Right); wait(200); snap("settings-changed")
            console.warn("### settings " + JSON.stringify(Store.settings))
            goHome(); wait(500); snap("home-filled")
            homeSelect("subs"); keyClick(Qt.Key_Return); waitLoaded(); wait(800); cur().list.currentIndex = 0
            keyClick(Qt.Key_Return); wait(300); log("confirm"); snap("unsubscribe-confirm")

            // by now (or soon) it has tried to stream, fetched the file, tried that and stopped trying
            var slog = ""
            tv(function () { Store.call("stream_log", [], function (t) { slog = t }); return slog.indexOf("Player gave up") >= 0 }, 180000)
            console.warn("### stream log: " + slog.split("\n").reverse().join(" | "))
            verify(slog.indexOf("Playing the saved copy") >= 0, "fetched the whole file instead")
            verify(!Player.reconnecting && !Player.waitingCopy, "stops retrying an episode that never starts")

            appLoader.item.visible = false
            coverLoader.active = true; wait(800); snap("cover")
        }
    }
}
