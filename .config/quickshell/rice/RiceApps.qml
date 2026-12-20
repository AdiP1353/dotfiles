pragma Singleton

// Finding an app's window and taking you there, shared by the launcher, the
// tray icons and the launcher's /setups.
//   windowFor(hints)      the most recently used window whose class matches
//                         one of the hints (desktop-entry id, StartupWMClass,
//                         name, tray id...)
//   focus(window, ws)     go to it; a window hidden in a special workspace
//                         (scratchpad, background) is brought onto `ws`
//                         (default: the workspace you're on) first
//   openOrFocus(entry)    focus the app if it's open, start it if not

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    function norm(s) { return String(s || "").toLowerCase().replace(/\.desktop$/, "") }
    function last(s) { return norm(s).split(".").pop() }

    function hintsFor(entry) {
        if (!entry) return []
        const hs = [entry.startupClass, entry.id, entry.name].filter(h => h).map(norm)
        // launcher entries named after their wrapper: spotify-launcher -> spotify,
        // whatsapp-linux-desktop -> whatsapp
        for (const h of hs.slice()) {
            const bare = h.replace(/(-launcher|-linux-desktop|-desktop|-bin)$/, "")
            if (bare !== h) hs.push(bare)
        }
        return hs
    }

    function classMatches(hints, cls) {
        const c = norm(cls)
        return !!c && hints.map(norm).filter(h => h).some(h => c === h || last(c) === last(h) || c === last(h))
    }

    function windowFor(hints) {
        Hyprland.refreshToplevels()
        const wins = Hyprland.toplevels.values.filter(t => classMatches(hints, t.lastIpcObject && t.lastIpcObject.class))
            .sort((a, b) => ((a.lastIpcObject && a.lastIpcObject.focusHistoryID) ?? 99) - ((b.lastIpcObject && b.lastIpcObject.focusHistoryID) ?? 99))
        return wins[0] || null
    }

    // The same, over a `hyprctl clients -j` list (always current).
    function clientFor(hints, clients) {
        return clients.filter(c => classMatches(hints, c.class) || classMatches(hints, c.initialClass))
            .sort((a, b) => (a.focusHistoryID ?? 99) - (b.focusHistoryID ?? 99))[0] || null
    }

    // Keep the window list current between uses, so windowFor() (launcher,
    // tray, bar) also sees windows that opened or moved a moment ago.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode"].includes(event.name))
                Hyprland.refreshToplevels()
        }
    }

    function focus(w, ws) {
        if (!w) return
        const addr = String(w.address).startsWith("0x") ? w.address : "0x" + w.address
        const cur = w.lastIpcObject && w.lastIpcObject.workspace
        const target = ws || (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.name : "")
        if (cur && String(cur.name).startsWith("special:") && target)
            Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + target + '", window = "address:' + addr + '" })')
        Hyprland.dispatch('hl.dsp.focus({ window = "address:' + addr + '" })')
    }

    // uwsm only takes well-formed desktop-entry ids. Steam names its game
    // shortcuts after the game ("Godot Engine.desktop"), which uwsm rejects, so
    // those run their Exec line instead (steam steam://rungameid/N: starts Steam
    // if needed, then the game).
    // Quickshell's entry.id never has the .desktop extension, so always add it:
    // some ids end in ".desktop" as part of the name (Bitwarden's Flatpak is
    // com.bitwarden.desktop, file com.bitwarden.desktop.desktop).
    function launch(entry) {
        const id = String(entry.id) + ".desktop"
        const cmd = (entry.command || []).filter(c => !/^%[a-zA-Z]$/.test(c))
        if (/^[A-Za-z0-9_.-]+$/.test(id) || !cmd.length)
            Quickshell.execDetached(["uwsm", "app", "--", id])
        else
            Quickshell.execDetached(["uwsm", "app", "--"].concat(cmd))
    }

    function openOrFocus(entry) {
        const w = windowFor(hintsFor(entry))
        if (w) focus(w)
        else launch(entry)
    }
}
