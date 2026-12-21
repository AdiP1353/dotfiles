// The rice's own shell pieces, in the minimal style (THEME.md §3):
// the always-on top bar (one per screen), the app launcher, the window
// switcher (ALT + Tab), the shortcuts window (SUPER + H) and the display
// switcher (SUPER + P), the window menu (right-click the bar's window
// title, or SUPER + M), the terminal menu (right-click in Kitty) and the
// workspace overview (SUPER + Tab).
// noctalia still provides notifications, the control centre and OSDs; its own
// bar is switched off (bar.default.enabled = false in its config).
//
// Run:      qs -c rice -d     (started at login from Hyprland's autostart)
// Launcher: qs -c rice ipc call launcher toggle     (SUPER + Space)
// Shared look: Theme.qml, LyBox.qml, ActionButton.qml link to the wallhaven picker's.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    // read the launcher's /setups file straight away (singletons load lazily)
    // (RiceApps also starts keeping Hyprland's window list current from here)
    Component.onCompleted: { console.log("rice: " + Setups.list.length + " setups"); RiceApps.norm(""); Hyprland.refreshToplevels() }
    Variants {
        model: Quickshell.screens
        Bar {}
    }
    Variants {   // audio visualiser on the desktop, while music plays
        model: Quickshell.screens
        DesktopViz {}
    }

    Launcher { id: launcher }
    Shortcuts { id: shortcuts }
    DisplaySwitcher { id: display }
    WindowMenu { id: windowMenu }
    TermMenu { id: termMenu }
    Overview { id: overview }

    IpcHandler {
        target: "shortcuts"
        function toggle(): void { shortcuts.toggle() }
        function close(): void { shortcuts.close() }
        function search(q: string): void { shortcuts.show(); shortcuts.setQuery(q) }
        function results(): string { return shortcuts.results.map(r => r.keys + " = " + r.desc).join(" | ") }
    }

    IpcHandler {
        target: "display"
        function toggle(): void { display.open ? display.step(1) : display.show() }   // SUPER + P
        function close(): void { display.close() }
        function apply(): void { display.apply() }
        function state(): string { return (display.open ? "open " : "closed ") + display.current + " sel:" + display.selected + " ext:" + display.external }
    }

    IpcHandler {   // launcher setups (Setups.qml): also usable from keys / scripts
        target: "setups"
        function run(name: string): void { Setups.run(name) }
        function list(): string { return Setups.list.map(x => x.name).join(", ") }
        // which app each line of a setup would open (dry run)
        function check(name: string): string {
            return Setups.check(name, Hyprland.toplevels.values.map(t => t.lastIpcObject).filter(o => o && o.address))
        }
    }

    IpcHandler {   // the bar's toggles (Status.qml): SUPER + SHIFT + D / A
        target: "status"
        function toggleDnd(): void { RiceStatus.toggleDnd() }
        function toggleAwake(): void { RiceStatus.toggleAwake() }
        function state(): string { return "dnd " + RiceStatus.dnd + ", awake " + RiceStatus.awake }
    }

    IpcHandler {
        target: "windowmenu"
        function toggle(): void { windowMenu.open ? windowMenu.close() : windowMenu.show(-1) }   // SUPER + M
        function openAt(x: int): void { windowMenu.show(x) }
        function openAtCursor(): void { windowMenu.showAtCursor() }   // ALT + right-click
        function close(): void { windowMenu.close() }
        function state(): string { return (windowMenu.open ? "open " : "closed ") + windowMenu.addr + " rows:" + windowMenu.rows.map(r => r.id).join(",") + " ws:" + windowMenu.workspaces.join(",") }
    }

    IpcHandler {   // right-click in Kitty (kitty.conf: mouse_map right)
        target: "termmenu"
        function openAtCursor(): void { termMenu.showAtCursor() }
        function close(): void { termMenu.close() }
        function state(): string { return (termMenu.open ? "open " : "closed ") + termMenu.addr + " row:" + termMenu.row }
    }

    IpcHandler {   // SUPER + Tab, four-finger swipe up
        target: "overview"
        function toggle(): void { overview.toggle() }
        function open(): void { if (!overview.open) overview.show() }
        function close(): void { overview.close() }
        function state(): string { return (overview.open ? "open " : "closed ") + overview.spaces.map(s => s.name + ":" + s.windows.length).join(" ") + " selected:" + overview.selected + " cols:" + overview.layout.cols }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.toggle() }
        function open(): void { launcher.show() }
        function close(): void { launcher.close() }
        function query(text: string): void { launcher.show(); launcher.setQuery(text) }
        function state(): string { return (launcher.open ? "open" : "closed") + " matches:" + launcher.matches.map(a => a.name).join(", ") }
    }
}
