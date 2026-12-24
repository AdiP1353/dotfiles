// Terminal menu, minimal style (THEME.md §3): right-click inside Kitty (the
// menu opens at the cursor) for the usual terminal options, as plain
// lowercase lines in one 2px box, each with its Kitty shortcut dimmed on the
// right. The selected line is bright with a 1px accent underline.
//
//   copy  paste  new tab  new window  scrollback  clear
//
// Kitty opens it (kitty.conf: mouse_map right). Each line just sends that
// Kitty shortcut to the window that was clicked, so it does exactly what the
// keys do: copy copies the selection, clear resets the screen and scrollback.
// Programs that use the mouse (vim, btop...) keep plain right-click; there,
// SHIFT + right-click opens this menu.
// Keys: Up/Down, Enter, Esc or a click outside closes. Opens instantly.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: win
    CornerGuard {}   // a right-click on pixel (0, 0) crashed the shell: CornerGuard.qml
    property bool open: false
    visible: open

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "rice-termmenu"

    property string addr: ""         // the terminal window, captured when the menu opens
    property string title: ""
    property int row: 0
    property real menuX: 0
    property real menuY: 0

    // Kitty's default shortcuts (kitty_mod = CTRL + SHIFT)
    readonly property var rows: [
        { id: "copy",       label: "copy",       key: "c",      hint: "ctrl shift c" },
        { id: "paste",      label: "paste",      key: "v",      hint: "ctrl shift v" },
        { id: "tab",        label: "new tab",    key: "t",      hint: "ctrl shift t" },
        { id: "window",     label: "new window", key: "n",      hint: "ctrl shift n" },
        { id: "scrollback", label: "scrollback", key: "h",      hint: "ctrl shift h" },
        { id: "clear",      label: "clear",      key: "Delete", hint: "ctrl shift del" }
    ]

    // The window under the mouse, straight from Hyprland: floating ones sit
    // on top, then the most recently used (as in WindowMenu.qml).
    function showAtCursor() { info.running = true }
    Process {
        id: info
        command: ["sh", "-c", "hyprctl cursorpos -j; echo RICE_SPLIT; hyprctl clients -j; echo RICE_SPLIT; hyprctl monitors -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("RICE_SPLIT")
                const parse = (t, d) => { try { return JSON.parse(t) } catch (e) { return d } }
                const cur = parse(parts[0], null), clients = parse(parts[1], []), mons = parse(parts[2], [])
                if (!cur) return
                const mon = mons.find(m => cur.x >= m.x && cur.x < m.x + m.width && cur.y >= m.y && cur.y < m.y + m.height)
                if (!mon) return
                const shown = [mon.activeWorkspace && mon.activeWorkspace.id, mon.specialWorkspace && mon.specialWorkspace.id]
                const under = clients.filter(c => c.mapped && !c.hidden
                        && (shown.includes(c.workspace.id) || c.pinned)
                        && cur.x >= c.at[0] && cur.x < c.at[0] + c.size[0]
                        && cur.y >= c.at[1] && cur.y < c.at[1] + c.size[1])
                    .sort((a, b) => (b.floating - a.floating) || (a.focusHistoryID - b.focusHistoryID))
                if (!under.length) return
                const scr = Quickshell.screens.find(s => s.name === mon.name)
                if (scr) win.screen = scr
                win.addr = under[0].address
                win.title = (under[0].title || under[0].class || "terminal").toLowerCase()
                win.menuX = cur.x - mon.x
                win.menuY = cur.y - mon.y
                win.row = 0
                win.open = true
                keys.forceActiveFocus()
            }
        }
    }
    function close() { open = false }

    // Close first, then send the keys once the menu has let go of the
    // keyboard, so they land in the terminal.
    property string pendingKey: ""
    function run(i) {
        pendingKey = rows[i].key
        close()
        send.restart()
    }
    Timer {
        id: send
        interval: 50
        onTriggered: Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "CTRL SHIFT", key = "' + win.pendingKey
                                       + '", window = "address:' + win.addr + '" })')
    }

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: win.close() }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            const n = win.rows.length
            switch (event.key) {
            case Qt.Key_Down: case Qt.Key_Tab: win.row = (win.row + 1) % n; break
            case Qt.Key_Up: case Qt.Key_Backtab: win.row = (win.row - 1 + n) % n; break
            case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: win.run(win.row); break
            case Qt.Key_Escape: win.close(); break
            default: return
            }
            event.accepted = true
        }
    }

    LyBox {
        id: box
        color: Theme.surface
        width: 260
        height: col.implicitHeight + Theme.s3 * 2
        // at the cursor, kept on screen and below the bar
        x: Math.min(Math.max(4, win.menuX), win.width - width - 4)
        y: Math.min(Math.max(30 + 4, win.menuY), win.height - height - 4)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.s3 }
            spacing: Theme.s2

            Text {   // which window this is for
                width: parent.width
                elide: Text.ElideRight
                text: win.title
                color: Theme.textDim
                bottomPadding: Theme.s1
                font { family: Theme.font; pointSize: Theme.small }
            }

            Repeater {
                model: win.rows
                Item {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === win.row
                    width: col.width
                    height: 20

                    Text {
                        id: label
                        anchors.verticalCenter: parent.verticalCenter
                        text: line.modelData.label
                        color: line.sel ? Theme.text : Theme.textDim
                        font { family: Theme.font; pointSize: Theme.fontSize }
                    }
                    Rectangle {   // accent underline on the selected line
                        visible: line.sel
                        anchors { left: label.left; right: label.right; top: label.bottom; topMargin: 1 }
                        height: 1
                        color: Theme.primary
                    }
                    Text {   // the Kitty shortcut that does the same
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: line.modelData.hint
                        color: Theme.textDim
                        opacity: 0.6
                        font { family: Theme.font; pointSize: Theme.small }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: win.row = line.index
                        onClicked: win.run(line.index)
                    }
                }
            }
        }
    }
}
