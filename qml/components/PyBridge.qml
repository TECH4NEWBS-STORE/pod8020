import QtQuick 2.0
import io.thp.pyotherside 1.3
import "."

// Loaded by Store.qml through a Loader so a missing PyOtherSide shows a message instead of crashing.
Python {
    id: py

    function api(name, args, cb) {
        call("pod8020.api", [name, args || []], function (res) { if (cb) cb(res) })
    }

    Component.onCompleted: {
        setHandler("dlProgress", function (key, done, total) { Store._dlProgress(key, done, total) })
        setHandler("dlDone", function (key, ok, err, entry) { Store._dlDone(key, ok, err, entry) })
        setHandler("refreshProgress", function (i, n, title) { Store._refreshProgress(i, n, title) })
        setHandler("feedUpdated", function (id, n) { Store._feedUpdated(id, n) })
        setHandler("refreshDone", function (n, errors, subs) { Store._refreshDone(n, errors, subs) })
        setHandler("streamResolved", function (url, real) { Store._streamResolved(url, real) })
        setHandler("streamSaved", function (url, path) { Store.streamSaved(url, path) })
        setHandler("streamProgress", function (url, percent) { Store.streamProgress(url, percent) })
        setHandler("log", function (msg) { console.log("pod8020: " + msg) })
        addImportPath(Qt.resolvedUrl("../../python"))
        importModule("pod8020", function () { Store._ready() })
    }
    onError: Store._pyError(traceback)
}
