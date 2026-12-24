// Overview, minimal style (THEME.md §3): SUPER + Tab, or swipe up with four
// fingers. Every workspace on this screen side by side, each window where it
// sits, plus an empty "new" workspace at the end.
//
//   drag a window onto a workspace   move it there (you stay in the overview)
//   click a window                   go to it
//   click a workspace                go there
//   middle-click a window            close it
//   arrows + Enter, or 1 - 9         go to a workspace
//   Esc, SUPER + Tab, or a click on the background closes it
//
// Window pictures are one still frame each, taken when the overview opens
// (or when a change refreshes it). Opens and closes instantly, like the
// window menu: it is opened from the keyboard many times a day.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: ov
    CornerGuard {}   // a right-click on pixel (0, 0) crashed the shell: CornerGuard.qml
    property bool open: false
    visible: open

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "rice-overview"

    property string monName: ""
    property real monX: 0
    property real monY: 0
    property real monW: 1920
    property real monH: 1080
    property int currentId: 0
    property var spaces: []         // [{ id, name, windows: [hyprctl client...] }], last one { id: -1, name: "new" }
    property int selected: 0        // keyboard selection, an index into spaces

    function toggle() { open ? close() : show() }
    function show() { monName = ""; Hyprland.refreshToplevels(); load() }
    function close() { endDrag(false); open = false }

    // ---- data: straight from hyprctl, so it is always current ----
    property bool loadAgain: false
    function load() { if (info.running) loadAgain = true; else info.running = true }
    Process {
        id: info
        command: ["sh", "-c", "hyprctl clients -j; echo RICE_SPLIT; hyprctl workspaces -j; echo RICE_SPLIT; hyprctl monitors -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("RICE_SPLIT")
                const parse = (t, d) => { try { return JSON.parse(t) } catch (e) { return d } }
                const clients = parse(parts[0], []), wss = parse(parts[1], []), mons = parse(parts[2], [])
                const m = mons.find(x => x.name === ov.monName) || mons.find(x => x.focused) || mons[0]
                if (!m) return
                const turned = m.transform % 2 === 1
                ov.monName = m.name
                ov.monX = m.x
                ov.monY = m.y
                ov.monW = (turned ? m.height : m.width) / m.scale
                ov.monH = (turned ? m.width : m.height) / m.scale
                ov.currentId = m.activeWorkspace ? m.activeWorkspace.id : 0
                const list = wss.filter(w => w.id > 0 && w.monitor === m.name)
                    .sort((a, b) => a.id - b.id)
                    .map(w => ({
                        id: w.id,
                        name: String(w.name),
                        // stacking order: tiled under floating, most recently used on top
                        windows: clients.filter(c => c.workspace && c.workspace.id === w.id && c.mapped !== false && !c.hidden)
                            .sort((a, b) => (a.floating - b.floating) || (b.focusHistoryID - a.focusHistoryID))
                    }))
                // "new" is the lowest workspace number not in use. (Hyprland's own
                // "first empty workspace" can be 1, 2 or 3: they always exist,
                // even empty, and have their own tiles here.)
                const used = new Set(wss.map(w => w.id))
                let fresh = 1
                while (used.has(fresh)) fresh++
                list.push({ id: -1, name: "new", windows: [], fresh: fresh })
                ov.spaces = list
                if (!ov.open) {
                    const scr = Quickshell.screens.find(s => s.name === m.name)
                    if (scr) ov.screen = scr
                    ov.selected = Math.max(0, list.findIndex(s => s.id === ov.currentId))
                    ov.open = true
                    keys.forceActiveFocus()
                } else {
                    ov.selected = Math.min(ov.selected, list.length - 1)
                }
            }
        }
        onExited: if (ov.loadAgain) { ov.loadAgain = false; running = true }
    }

    // Anything that changes what the overview shows refreshes it while it is open.
    Timer { id: settle; interval: 60; onTriggered: ov.load() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (ov.open && !ov.dragging && ["openwindow", "closewindow", "movewindowv2", "workspacev2",
                    "createworkspacev2", "destroyworkspacev2", "changefloatingmode"].includes(event.name))
                settle.restart()
        }
    }

    // ---- actions ----
    function dispatch(lua) { Hyprland.dispatch(lua) }
    function target(space) { return space.id === -1 ? space.fresh : space.id }
    function goTo(space) {
        dispatch('hl.dsp.focus({ workspace = "' + target(space) + '" })')
        close()
    }
    function focusWindow(c) { dispatch('hl.dsp.focus({ window = "address:' + c.address + '" })'); close() }
    function closeWindow(c) { dispatch('hl.dsp.window.close({ window = "address:' + c.address + '" })') }
    function moveWindow(c, space) {
        dispatch('hl.dsp.window.move({ workspace = "' + target(space)
                 + '", follow = false, window = "address:' + c.address + '" })')
    }

    // ---- dragging a window between workspaces ----
    property bool dragging: false
    property var dragClient: null
    property int dragFrom: 0          // workspace id the window is on
    property int dropIndex: -1        // the tile under the cursor, or -1
    property point grab: Qt.point(0, 0)   // where in the window it was picked up

    function beginDrag(thumb, client, spaceId, p) {
        const at = thumb.mapToItem(root, 0, 0)
        grab = Qt.point(p.x - at.x, p.y - at.y)
        ghost.width = thumb.width
        ghost.height = thumb.height
        ghost.toplevel = thumb.toplevel
        dragClient = client
        dragFrom = spaceId
        dragging = true
        moveDrag(p)
    }
    function moveDrag(p) {
        ghost.x = p.x - grab.x
        ghost.y = p.y - grab.y
        dropIndex = -1
        for (let i = 0; i < tiles.count; i++) {
            const f = tiles.itemAt(i).frame
            const q = f.mapFromItem(root, p.x, p.y)
            if (q.x >= 0 && q.y >= 0 && q.x <= f.width && q.y <= f.height) { dropIndex = i; break }
        }
    }
    function endDrag(drop) {
        if (!dragging) return
        const space = dropIndex >= 0 ? spaces[dropIndex] : null
        if (drop && space && space.id !== dragFrom) moveWindow(dragClient, space)
        dragging = false
        dragClient = null
        dropIndex = -1
        ghost.toplevel = null
        settle.restart()
    }

    // ---- layout: the grid that makes the tiles as large as possible ----
    readonly property real gap: 24
    readonly property real labelH: 24
    readonly property real hintH: 40
    readonly property var layout: {
        const n = Math.max(1, spaces.length)
        const W = width - gap * 2, H = height - gap * 2 - hintH
        let best = { cols: 1, s: 0 }
        for (let cols = 1; cols <= n; cols++) {
            const rows = Math.ceil(n / cols)
            const s = Math.min((W - gap * (cols - 1)) / cols / monW,
                               (H - gap * (rows - 1) - labelH * rows) / rows / monH)
            if (s > best.s) best = { cols: cols, s: s }
        }
        best.s = Math.min(best.s, 0.36)      // a few workspaces shouldn't fill the screen
        return best
    }

    Item {
        id: root
        anchors.fill: parent

        Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.surface, 0.97) }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: ov.close() }

        Item {
            id: keys
            focus: true
            Keys.onPressed: event => {
                const n = ov.spaces.length, cols = ov.layout.cols
                if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                    ov.dispatch('hl.dsp.focus({ workspace = ' + (event.key - Qt.Key_0) + ' })')
                    ov.close()
                    event.accepted = true
                    return
                }
                switch (event.key) {
                case Qt.Key_Escape: ov.close(); break
                case Qt.Key_Right: case Qt.Key_Tab: ov.selected = (ov.selected + 1) % n; break
                case Qt.Key_Left: case Qt.Key_Backtab: ov.selected = (ov.selected - 1 + n) % n; break
                case Qt.Key_Down: if (ov.selected + cols < n) ov.selected += cols; break
                case Qt.Key_Up: if (ov.selected - cols >= 0) ov.selected -= cols; break
                case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: ov.goTo(ov.spaces[ov.selected]); break
                default: return
                }
                event.accepted = true
            }
        }

        Grid {
            id: grid
            columns: ov.layout.cols
            spacing: ov.gap
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -ov.hintH / 2

            Repeater {
                id: tiles
                model: ov.spaces

                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool current: modelData.id === ov.currentId
                    readonly property bool target: ov.dragging && ov.dropIndex === index && modelData.id !== ov.dragFrom
                    readonly property bool picked: !ov.dragging && ov.selected === index
                    property alias frame: frame
                    width: ov.monW * ov.layout.s
                    height: frame.height + ov.labelH

                    Rectangle {
                        id: frame
                        width: parent.width
                        height: ov.monH * ov.layout.s
                        color: tile.target ? Qt.alpha(Theme.primary, 0.12) : Theme.surfaceContainer
                        border.width: 2
                        border.color: tile.target || tile.picked ? Theme.primary : tile.current ? Theme.text : Theme.outlineVariant
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (!ov.dragging) ov.selected = tile.index
                            onClicked: ov.goTo(tile.modelData)
                        }

                        Text {   // the "new" workspace: a plain plus
                            visible: tile.modelData.id === -1
                            anchors.centerIn: parent
                            text: "+"
                            color: tile.target || tile.picked ? Theme.text : Theme.textDim
                            font { family: Theme.font; pointSize: Theme.fontSize * 2 }
                        }

                        Repeater {
                            model: tile.modelData.windows

                            Item {
                                id: thumb
                                required property var modelData
                                readonly property var toplevel: Hyprland.toplevels.values.find(
                                    t => "0x" + String(t.address).replace(/^0x/, "") === modelData.address) ?? null
                                readonly property bool lifted: ov.dragging && ov.dragClient && ov.dragClient.address === modelData.address
                                x: (modelData.at[0] - ov.monX) * ov.layout.s
                                y: (modelData.at[1] - ov.monY) * ov.layout.s
                                width: Math.max(8, modelData.size[0] * ov.layout.s)
                                height: Math.max(8, modelData.size[1] * ov.layout.s)
                                opacity: lifted ? 0.3 : 1

                                Rectangle { anchors.fill: parent; color: Theme.surfaceContainerHigh }
                                ScreencopyView {
                                    id: pic
                                    anchors.fill: parent
                                    captureSource: thumb.toplevel ? thumb.toplevel.wayland : null
                                    live: false
                                    constraintSize: Qt.size(Math.ceil(thumb.width * 2), Math.ceil(thumb.height * 2))
                                }
                                Text {   // until (or unless) the picture arrives: the app's name
                                    visible: !pic.hasContent
                                    anchors.centerIn: parent
                                    width: parent.width - Theme.s2 * 2
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: String(thumb.modelData.class || thumb.modelData.title || "window").toLowerCase().split(".").pop()
                                    color: Theme.textDim
                                    font { family: Theme.font; pointSize: Theme.small }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: "transparent"
                                    border.width: 1
                                    border.color: area.containsMouse && !ov.dragging ? Theme.primary : Theme.outlineVariant
                                }

                                MouseArea {
                                    id: area
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: ov.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    preventStealing: true
                                    property point start: Qt.point(0, 0)
                                    property bool moved: false
                                    onEntered: if (!ov.dragging) ov.selected = tile.index
                                    onPressed: mouse => {
                                        moved = false
                                        start = mapToItem(root, mouse.x, mouse.y)
                                    }
                                    onPositionChanged: mouse => {
                                        if (!(pressedButtons & Qt.LeftButton)) return
                                        const p = mapToItem(root, mouse.x, mouse.y)
                                        if (!ov.dragging && Math.hypot(p.x - start.x, p.y - start.y) > 6) {
                                            moved = true
                                            ov.beginDrag(thumb, thumb.modelData, tile.modelData.id, p)
                                        }
                                        if (ov.dragging) ov.moveDrag(p)
                                    }
                                    onReleased: mouse => { if (mouse.button === Qt.LeftButton && ov.dragging) ov.endDrag(true) }
                                    onCanceled: ov.endDrag(false)
                                    onClicked: mouse => {
                                        if (moved) return
                                        if (mouse.button === Qt.MiddleButton) ov.closeWindow(thumb.modelData)
                                        else ov.focusWindow(thumb.modelData)
                                    }
                                }
                            }
                        }
                    }

                    Text {   // the workspace's name, bright with an accent underline when you're on it (as in the bar)
                        id: label
                        anchors { top: frame.bottom; topMargin: Theme.s1; horizontalCenter: frame.horizontalCenter }
                        text: tile.modelData.name
                        color: tile.current || tile.picked || tile.target ? Theme.text : Theme.textDim
                        font { family: Theme.font; pointSize: Theme.fontSize }
                    }
                    Rectangle {
                        visible: tile.current
                        anchors { left: label.left; right: label.right; top: label.bottom; topMargin: 1 }
                        height: 1
                        color: Theme.primary
                    }
                }
            }
        }

        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: ov.gap }
            text: "drag a window onto a workspace to move it · click to go there · middle-click closes · esc"
            color: Theme.textDim
            font { family: Theme.font; pointSize: Theme.small }
        }

        // the window being dragged: its picture follows the cursor
        Item {
            id: ghost
            visible: ov.dragging
            z: 10
            property var toplevel: null
            Rectangle { anchors.fill: parent; color: Theme.surfaceContainerHigh }
            ScreencopyView {
                anchors.fill: parent
                captureSource: ghost.toplevel ? ghost.toplevel.wayland : null
                live: false
                constraintSize: Qt.size(Math.ceil(ghost.width * 2), Math.ceil(ghost.height * 2))
            }
            Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Theme.primary }
        }
    }
}
