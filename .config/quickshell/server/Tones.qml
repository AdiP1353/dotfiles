pragma Singleton

// Colours that mean something in this window, on top of the wallpaper's
// palette (which has no green or yellow): the terminals' fixed ones
// (kitty/themes/rice-minimal.conf). Clickable things use the accent instead.

import QtQuick
import Quickshell

Singleton {
    // false while the server cannot be seen: what the boxes show is old then,
    // so nothing in them may look like it is fine (or wrong) right now
    property bool live: true

    readonly property color fine: "#9fb98a"
    readonly property color look: "#cdb98a"
    readonly property color fresh: "#8fbcb6"
    readonly property color wrong: Theme.error

    readonly property color good: live ? fine : Theme.textDim     // running, done, enough space
    readonly property color warn: live ? look : Theme.textDim     // worth a look: restart needed, getting full
    readonly property color bad: live ? wrong : Theme.textDim

    function level(share) { return share >= 0.85 ? bad : share >= 0.75 ? warn : good }
    // what a phone alert is about, from watch.py, else from its title (it happened: the same colours when not live)
    function event(e) {
        const said = { good: fine, warn: look, info: fresh, bad: wrong }[e.tone]
        if (said) return said
        const t = e.title.toLowerCase()
        return e.urgent || /fail|problem|issue|down\b|error/.test(t) ? wrong
            : /attention|manual|needed|update/.test(t) ? look
            : /import|downloaded|complete|available|\bup\b/.test(t) ? fine : fresh
    }
}
