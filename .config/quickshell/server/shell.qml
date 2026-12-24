// Home server window: what is up, what happened, waiting updates and the tank
// commands. A normal window (tiles like any app), in the minimal style.
//
// Run:   ./watch.py open     (the launcher's "Home server"; focuses it if open)
// Keys:  type a tank command, Enter runs it in a terminal, Esc clears, then closes
//        Tab goes through everything clickable, Enter or Space presses it, Esc goes
//        back to the field, Up / Down / Page Up / Page Down scroll
//
// It only reads files: watch.py (rice-server.service) asks the server and
// sends the notifications, also while this window is closed. Look: Layout.qml.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string watcher: Quickshell.shellDir + "/watch.py"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/rice/server"

    property var status: ({})
    property var events: []
    property bool connected: false        // the phone alerts come here too
    property string connectError: ""
    property real now: Date.now() / 1000

    // The lists the boxes are made of. Each only changes when its content does:
    // a new list rebuilds its lines, which would drop the keyboard focus on them.
    property var problems: []
    property var machines: []
    property var disks: []
    property var backups: []
    property var apps: []
    property var commands: []
    property var updates: null
    function keep(name, value) { if (JSON.stringify(root[name]) !== JSON.stringify(value)) root[name] = value }
    function take(s) {
        status = s
        keep("problems", s.problems || [])
        keep("machines", s.machines || [])
        keep("disks", (s.disks || []).concat(s.vm_disk ? [s.vm_disk] : []))
        keep("backups", s.backups || [])
        keep("apps", s.apps || [])
        keep("commands", s.commands || [])
        keep("updates", s.updates || null)
        now = Date.now() / 1000
        if (checking && (s.tried || 0) > asked) { checking = false; checkFailed = false }
    }

    // The service checks every 2 minutes: much older means that it is not running.
    property bool down: false             // it could not be asked to check just now
    readonly property bool stopped: down || !!status.tried && now - status.tried > 600
    // what the boxes show is how things are now, not how they were
    readonly property bool live: !!status.tried && !stopped && !status.link && !status.error

    // "check now": shown until the answer is there
    property bool checking: false
    property bool checkFailed: false
    property real asked: 0
    function check() { asked = Date.now() / 1000; checkFailed = false; checking = true; giveUp.restart(); refresh() }
    Timer { id: giveUp; interval: 60000; onTriggered: { root.checkFailed = root.checking; root.checking = false } }

    function parse(text, fallback) { try { return JSON.parse(text) } catch (e) { return fallback } }
    function age(t) {
        const s = Math.max(0, now - t)
        return s < 90 ? "just now" : span(s) + " ago"
    }
    function span(s) {
        return s < 3600 ? Math.max(1, Math.floor(s / 60)) + " min" : s < 86400 * 2 ? Math.floor(s / 3600) + " h" : Math.floor(s / 86400) + " days"
    }
    function refresh() { refreshProc.running = true }
    Process {
        id: refreshProc
        command: [root.watcher, "refresh"]
        stderr: StdioCollector {}
        onExited: code => { root.down = code !== 0; if (code) root.checking = false }
    }
    function startWatcher() { startProc.running = true }
    readonly property bool starting: startProc.running
    Process {
        id: startProc
        command: ["systemctl", "--user", "restart", "rice-server.service"]
        stderr: StdioCollector {}
        onExited: code => { if (!code) root.check() }
    }
    function run(words) { Quickshell.execDetached(["kitty", "--class", "rice-server", "--title", "tank " + words, "-e", watcher, "run", words]) }
    function connectAlerts() { connectError = ""; connectProc.running = true }

    FileView {
        id: statusFile
        path: root.stateDir + "/status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.take(root.parse(text(), root.status))
    }
    FileView {
        id: eventsFile
        path: root.stateDir + "/events.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.events = root.parse(text(), []).slice().reverse()
    }
    FileView {
        id: topicFile
        path: root.stateDir + "/topic"
        printErrors: false
        onLoaded: root.connected = true
        onLoadFailed: root.connected = false
    }
    Process {
        id: connectProc
        command: [root.watcher, "connect"]
        stderr: StdioCollector { id: connectErr }
        onExited: code => { root.connectError = code ? (connectErr.text.trim().split("\n").pop() || "did not work") : ""; topicFile.reload() }
    }
    readonly property bool connecting: connectProc.running

    // A file that did not exist yet is not watched: look again until it is there.
    Timer {
        interval: 2000; repeat: true
        running: !root.status.tried || !root.connected || root.events.length === 0
        onTriggered: {
            if (!root.status.tried) statusFile.reload()
            if (!root.connected) topicFile.reload()
            if (root.events.length === 0) eventsFile.reload()
        }
    }

    // While the window is open the server is asked more often.
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { root.now = Date.now() / 1000; root.refresh() } }

    // Qt.quit() is not connected in Quickshell: end its own process (see wallhaven).
    Process { id: quitProc; command: ["sh", "-c", "kill $PPID"] }
    function close() { quitProc.running = true }

    IpcHandler {
        target: "server"
        function close(): void { root.close() }
        function prompt(words: string): void { layout.fill(words) }
        function state(): string { return (root.status.link || "ok") + " problems:" + root.problems.length + " events:" + root.events.length + " columns:" + layout.columns }
    }

    FloatingWindow {
        CornerGuard {}   // a right-click on pixel (0, 0) crashed the shell: CornerGuard.qml
        title: "home server"
        implicitWidth: 1240
        implicitHeight: 748
        color: Theme.surface
        onVisibleChanged: if (!visible) root.close()

        Layout { id: layout; anchors.fill: parent; app: root }
    }
}
