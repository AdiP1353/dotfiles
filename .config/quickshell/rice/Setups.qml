pragma Singleton

// The launcher's "/" setups, read from ~/.config/rice/setups.conf (watched:
// edits apply at once). run(name) opens each listed app on its workspace,
// moving apps that are already open instead of opening them twice, then goes
// to the setup's "go" workspace.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: setups
    readonly property string path: Quickshell.env("HOME") + "/.config/rice/setups.conf"
    property var list: []           // [{ name, about, go, apps: [{ ws, app }] }]

    FileView {
        id: file
        path: setups.path
        watchChanges: true
        onFileChanged: reload()
        onLoaded: setups.list = setups.parse(text())
        printErrors: false
    }

    function parse(t) {
        const out = []; let cur = null
        for (let raw of String(t).split("\n")) {
            const line = raw.replace(/^\s+|\s+$/g, "")
            if (!line || line.startsWith("#")) continue
            const sec = line.match(/^\[(.+)\]$/)
            if (sec) { cur = { name: sec[1].trim().toLowerCase(), about: "", go: "", apps: [] }; out.push(cur); continue }
            const kv = line.match(/^([^=]+?)\s*=\s*(.+)$/)
            if (!kv || !cur) continue
            const key = kv[1].trim(), val = kv[2].trim()
            if (key === "about") cur.about = val
            else if (key === "go") cur.go = val
            else cur.apps.push({ ws: key, app: val })
        }
        return out
    }

    function entryFor(name) {
        const n = String(name).toLowerCase()
        const apps = DesktopEntries.applications.values
        const id = a => String(a.id).toLowerCase().replace(/\.desktop$/, "")
        return apps.find(a => id(a) === n) || apps.find(a => a.name.toLowerCase() === n)
            || apps.find(a => (a.startupClass || "").toLowerCase() === n)
            || apps.find(a => id(a).split(".").pop() === n)
            || apps.find(a => a.name.toLowerCase().startsWith(n) || id(a).includes(n)) || null
    }

    function sh(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
    function luaStr(s) { return String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"') }
    function execOn(ws, cmd) {
        Hyprland.dispatch('hl.dsp.exec_cmd("' + luaStr(cmd) + '", { workspace = "' + luaStr(ws) + ' silent" })')
    }

    // Which windows are open comes straight from `hyprctl clients -j`.
    // (Quickshell's own window list fills in a moment after it is refreshed,
    // so reading it straight away missed windows opened since the last
    // refresh: those apps were started again instead of moved.)
    property string pending: ""
    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let cs = []
                try { cs = JSON.parse(text) } catch (e) {}
                const name = setups.pending
                setups.pending = ""
                setups.apply(name, cs.filter(c => c.mapped !== false))
            }
        }
    }

    function run(name) {
        if (!list.find(x => x.name === name)) return false
        pending = name
        clients.running = true
        return true
    }

    // A dry run for `qs -c rice ipc call setups check <name>`: which app each
    // line opens, and whether it is open now (moved) or not (started).
    function check(name, cs) {
        const s = list.find(x => x.name === name)
        if (!s) return "no setup " + name
        return s.apps.map(a => {
            if (a.app.startsWith("$")) return a.ws + ": " + a.app
            const e = entryFor(a.app)
            if (!e) return a.ws + ": NOT FOUND (" + a.app + ")"
            const c = RiceApps.clientFor(RiceApps.hintsFor(e), cs)
            return a.ws + ": " + e.id + (c ? " (open on " + c.workspace.name + ": will move)" : " (will start)")
        }).join(" | ")
    }

    function apply(name, cs) {
        const s = list.find(x => x.name === name)
        if (!s) return false
        // windows a line has already moved, so two lines for the same app
        // (two firefox windows) take two different windows
        const used = new Set()
        for (const a of s.apps) {
            if (a.app.startsWith("$")) { execOn(a.ws, a.app.slice(1).trim()); continue }
            const e = entryFor(a.app)
            if (!e) { Quickshell.execDetached(["noctalia", "msg", "notification-show", "setup /" + s.name, "no app called " + a.app]); continue }
            const c = RiceApps.clientFor(RiceApps.hintsFor(e), cs.filter(c => !used.has(c.address)))
            if (c) {
                used.add(c.address)
                if (String(c.workspace.name) !== a.ws)
                    Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + luaStr(a.ws) + '", follow = false, window = "address:' + c.address + '" })')
            } else {
                // the entry's own command, without its %u / %f placeholders
                const cmd = (e.command || []).filter(c => !/^%[a-zA-Z]$/.test(c)).map(sh).join(" ")
                if (cmd) execOn(a.ws, cmd)
            }
        }
        const go = s.go || (s.apps[0] && s.apps[0].ws)
        if (go) Hyprland.dispatch('hl.dsp.focus({ workspace = "' + luaStr(go) + '" })')
        return true
    }
}
