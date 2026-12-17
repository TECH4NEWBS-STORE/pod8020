import QtQuick 2.0
FocusScope {
    id: stack
    property var pages: []
    property int depth: pages.length
    property bool busy: false
    property Item currentPage: pages.length ? pages[pages.length - 1] : null
    function _activate() {
        for (var i = 0; i < pages.length; i++) { pages[i].visible = (i === pages.length - 1); pages[i].status = 0 }
        if (currentPage) { currentPage.focus = true; currentPage.status = 2 }
    }
    function push(src, props) {
        var c = (typeof src === "string" || String(src).indexOf("file:") === 0) ? Qt.createComponent(String(src)) : src
        if (c.status === Component.Error) { console.warn("PUSH ERROR", c.errorString()); return null }
        var p = c.createObject(stack, props || {})
        if (!p) { console.warn("PUSH createObject failed", src, c.errorString()); return null }
        pages = pages.concat([p]); _activate(); return p
    }
    function pop(target) {
        if (pages.length <= 1) return
        var a = pages.slice()
        if (target) { while (a.length > 1 && a[a.length - 1] !== target) a.pop().destroy() }
        else a.pop().destroy()
        pages = a; _activate()
    }
    function find(fn) { for (var i = pages.length - 1; i >= 0; i--) if (fn(pages[i])) return pages[i]; return null }
}
