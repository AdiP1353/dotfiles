pragma Singleton

// The home server's state for the bar's "srv" item, as last written by the
// watcher (quickshell/server/watch.py, rice-server.service).

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: hs
    property var status: ({})
    property real now: Date.now() / 1000
    readonly property bool present: !!status.tried          // no watcher on this machine: no item
    readonly property int problems: (status.problems || []).length
    readonly property int updates: status.updates ? status.updates.rows.length : 0
    // unknown: offline, tailscale off, a failed check, or the watcher stopped
    readonly property bool unknown: status.link === "offline" || status.link === "no tailscale" || !!status.error || now - (status.tried || 0) > 600
    // machines and app parts that do not run; a late backup or a full disk is an issue, not "down"
    readonly property int down: (status.machines || []).filter(m => !m.ok).length
        + (status.apps || []).reduce((n, a) => n + a.parts.filter(p => !p.ok).length, 0)
    readonly property string word: unknown ? "?" : problems === 0 ? "ok" : status.link ? "down"
        : down > 0 ? down + " down" : problems + (problems === 1 ? " issue" : " issues")

    function open() { Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/server/watch.py", "open"]) }

    FileView {
        id: file
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/rice/server/status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { hs.status = JSON.parse(text()) } catch (e) {} hs.now = Date.now() / 1000 }
    }
    // also finds the file if the watcher starts after the bar
    Timer { interval: 60000; running: true; repeat: true; onTriggered: { hs.now = Date.now() / 1000; if (!hs.present) file.reload() } }
}
