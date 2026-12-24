// The window's look (THEME.md §3): 2px boxes, plain lowercase text, no icons.
// Colour means something (Tones.qml): green is fine, yellow worth a look, the
// error tone is wrong; all of it turns neutral while the server cannot be seen.
// Plain text is never clickable: a word in the accent with a line under it
// opens something (Link.qml), "$ words" on a filled strip is a command
// (Command.qml). The top two lines always have the same height, so a problem
// never moves the boxes. The boxes sit in one, two or three columns, depending
// on the width. Clicking an app opens its log; a tank command that changes
// something is only put in the "tank:" field, so nothing changes without Enter.

import QtQuick

Rectangle {
    id: layout
    required property var app

    readonly property var st: app.status
    readonly property int columns: width >= 1080 ? 3 : width >= 680 ? 2 : 1
    readonly property int gap: Theme.s2
    readonly property real boxW: (width - gap * 2 - (columns - 1) * gap) / columns
    // which boxes go in which column
    readonly property var plan: columns === 3 ? [[machines, disks, backups], [apps, tank], [updates, activity]]
        : columns === 2 ? [[machines, apps, disks], [updates, backups, activity, tank]]
        : [[updates, apps, activity, machines, disks, backups, tank]]
    property string hint: ""             // about the thing under the mouse, or with the keyboard focus
    property bool allProblems: false     // the problem list is opened (only by a click)

    color: Theme.surface
    Component.onCompleted: input.forceActiveFocus()
    Binding { target: Tones; property: "live"; value: layout.app.live }

    function place(box) {
        for (let c = 0; c < plan.length; c++) {
            let y = 0
            for (const b of plan[c]) {
                if (b === box) return Qt.point(c * (boxW + gap), y)
                y += b.height + gap
            }
        }
        return Qt.point(0, 0)
    }
    readonly property real tallest: Math.max(...plan.map(c => c.reduce((h, b) => h + b.height + gap, 0)))

    // ---- the "tank:" field ----
    property string need: ""             // the command that was put there and still misses its name
    property string needWhat: ""
    readonly property bool incomplete: need !== "" && input.text.trim() === need
    // only one half of the server answers: how old the other half ("host" / "vm") is, else ""
    function silentSince(half) {
        if (!app.live || st.silent !== half) return ""
        const t = (st.seen || {})[half]
        return t ? app.age(t) : "before"
    }
    function fill(words, blank) {
        need = blank ? words : ""; needWhat = blank || ""
        input.text = blank ? words + " " : words
        input.forceActiveFocus()
        input.cursorPosition = input.text.length
    }
    function submit() {
        const words = input.text.trim()
        if (words === "" || incomplete) return      // "backup" without its "what" would back up everything
        app.run(words)
        input.text = ""; need = ""
    }

    // ---- keyboard ----
    function scrollBy(d) { flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + d)) }
    function reveal(item) {
        if (!item.activeFocus) return
        const y = item.mapToItem(flick.contentItem, 0, 0).y
        if (y < flick.contentY + Theme.s4) flick.contentY = Math.max(0, y - Theme.s4 * 3)
        else if (y + item.height > flick.contentY + flick.height - Theme.s4)
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, y + item.height + Theme.s4 * 3 - flick.height))
    }
    function point(item, about) { if (item.hot) hint = about; else if (hint === about) hint = "" }
    Keys.onPressed: event => {
        event.accepted = true
        if (event.key === Qt.Key_Escape) input.forceActiveFocus()
        else if (event.key === Qt.Key_Down) scrollBy(48)
        else if (event.key === Qt.Key_Up) scrollBy(-48)
        else if (event.key === Qt.Key_PageDown) scrollBy(flick.height - 48)
        else if (event.key === Qt.Key_PageUp) scrollBy(48 - flick.height)
        else if (!input.activeFocus && /^[\x21-\x7e]$/.test(event.text) && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            input.forceActiveFocus(); input.insert(input.cursorPosition, event.text)     // typing always goes to the field
        } else event.accepted = false
    }

    // ---- top two lines: how it is, and what about it ----
    function headline() {
        if (!st.tried) return app.stopped ? "the background check is not running" : "waiting for the first check..."
        if (app.stopped) return "the background check is not running"
        if (st.error) return "the last check did not work"
        if (st.link === "offline") return "this laptop is offline"
        if (st.link === "no tailscale") return "tailscale is off"
        if (st.link) return "the server does not answer"
        const n = app.problems.length
        return n === 0 ? "everything is running" : n === 1 ? "1 problem" : n + " problems"
    }
    readonly property color headTone: !app.live ? (!st.tried && !app.stopped || !app.stopped && !st.error && ["offline", "no tailscale"].includes(st.link) ? Tones.look : Tones.wrong)
        : app.problems.length > 0 ? Tones.wrong : Tones.fine
    function detail() {
        const old = st.checked ? "below is how it was " + app.age(st.checked) : ""
        if (!app.live) return st.error && !app.stopped ? st.error : !st.tried ? "the boxes fill in after it" : old
        const u = app.updates ? app.updates.rows.length : 0
        return u === 0 ? "no problems, no updates waiting" : "no problems, " + u + (u === 1 ? " update waiting" : " updates waiting")
    }
    TextMetrics { id: mono; text: "0"; font { family: Theme.font; pointSize: Theme.fontSize } }
    readonly property real charW: mono.advanceWidth
    // how many problems fit on the second line, next to "all N"
    readonly property int fitting: {
        const list = app.problems
        const wide = p => p.text.length * charW + (p.logs ? Theme.s2 + 3 * charW : 0)
        const more = 8 * charW + Theme.s4
        let used = 0
        for (let i = 0; i < list.length; i++) {
            used += wide(list[i]) + (i ? Theme.s2 * 2 + charW : 0)
            if (used + (i < list.length - 1 ? more : 0) > header.width) return Math.max(1, i)
        }
        return list.length
    }

    component Problem: Row {
        id: problem
        required property var modelData
        property real room: 0            // the text is cut when it is wider than this
        property bool dot: false         // the bar's dim dot, between two on one line
        spacing: Theme.s2
        Label { visible: problem.dot; text: "\u00b7"; dim: true; opacity: 0.6 }
        Label { width: Math.min(implicitWidth, problem.room - (problem.modelData.logs ? Theme.s2 + 3 * layout.charW : 0)); elide: Text.ElideRight; text: problem.modelData.text; color: Tones.wrong }
        Link {
            visible: problem.modelData.logs !== ""
            text: "log"
            onHotChanged: layout.point(this, "opens: tank logs " + problem.modelData.logs)
            onClicked: layout.app.run("logs " + problem.modelData.logs)
        }
    }

    Column {
        id: header
        x: Theme.s3 + layout.gap; y: Theme.s3
        width: layout.width - x * 2
        spacing: Theme.s1
        Item {
            width: parent.width; height: 24
            Label {
                anchors { left: parent.left; right: checked.visible ? checked.left : again.left; rightMargin: Theme.s3; verticalCenter: parent.verticalCenter }
                elide: Text.ElideRight
                text: layout.headline()
                font.bold: true
                color: layout.headTone
            }
            Label {
                id: checked
                anchors { right: again.left; rightMargin: Theme.s3; verticalCenter: parent.verticalCenter }
                visible: text !== "" && (layout.columns > 1 || layout.app.live)
                text: layout.app.checking ? "" : layout.app.checkFailed ? "no answer yet" : layout.st.checked ? "checked " + layout.app.age(layout.st.checked) : ""
                color: layout.app.checkFailed ? Tones.look : Theme.textDim
                tiny: true
            }
            Link {
                id: again
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                readonly property bool starts: layout.app.stopped
                enabled: !layout.app.checking && !layout.app.starting
                text: layout.app.starting ? "starting..." : layout.app.checking ? "checking..." : starts ? "start it" : "check now"
                onHotChanged: layout.point(this, starts ? "starts the background check on this laptop" : "asks the server again; it also does this by itself")
                onClicked: starts ? layout.app.startWatcher() : layout.app.check()
            }
        }
        Item {   // one line, however many problems there are
            width: parent.width; height: 20
            Label {
                visible: !layout.app.live || layout.app.problems.length === 0
                width: parent.width; elide: Text.ElideRight
                text: layout.detail(); dim: true; tiny: true
            }
            Row {
                visible: layout.app.live && layout.app.problems.length > 0
                spacing: Theme.s2
                Repeater {
                    model: layout.allProblems ? [] : layout.app.problems.slice(0, layout.fitting)
                    Problem { required property int index; dot: index > 0; room: header.width - (layout.fitting < layout.app.problems.length ? 8 * layout.charW + Theme.s4 : 0) }
                }
                Item { visible: more.visible && !layout.allProblems; width: 1; height: 1 }
                Link {
                    id: more
                    visible: layout.allProblems || layout.fitting < layout.app.problems.length
                    text: layout.allProblems ? "show less" : "show all"
                    onClicked: layout.allProblems = !layout.allProblems
                }
            }
        }
        Repeater {
            model: layout.allProblems && layout.app.live ? layout.app.problems : []
            Problem { room: header.width }
        }
    }

    // A command and what it does, on as many lines as that needs.
    component Doing: Item {
        id: doing
        property alias words: command.words
        property alias blank: command.blank
        property string about: ""
        property string full: about
        signal clicked()
        width: parent ? parent.width : 0
        height: Math.max(command.height, says.y + says.implicitHeight)
        Command {
            id: command
            onHotChanged: layout.point(this, doing.full)
            onActiveFocusChanged: layout.reveal(this)
            onClicked: doing.clicked()
        }
        Label {
            id: says
            y: 3
            anchors { left: parent.left; leftMargin: 188; right: parent.right }
            wrapMode: Text.Wrap
            text: doing.about; dim: true; tiny: true
        }
    }

    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: bar.top; margins: layout.gap }
        contentHeight: layout.tallest - layout.gap
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Panel {
            id: machines
            old: layout.silentSince("host")
            title: "machines"
            readonly property var s: layout.st.server || null
            readonly property bool restart: !!s && (s.restart || !!layout.st.vm_restart)
            note: !s ? "" : restart ? "restart needed" : "on for " + layout.app.span(s.uptime)
            noteTone: restart ? Tones.warn : Theme.textDim
            width: layout.boxW
            x: layout.place(machines).x; y: layout.place(machines).y
            Label { visible: machines.s === null; text: "nothing yet"; dim: true }
            Label { visible: machines.s !== null; text: "the whole server"; dim: true; tiny: true }
            Meter { visible: machines.s !== null; name: "cpu"; share: machines.s ? machines.s.cpu : 0 }
            Meter { visible: machines.s !== null; name: "memory"; share: machines.s ? machines.s.memory : 0 }
            Label { visible: layout.app.machines.length > 0; topPadding: Theme.s1; text: "memory of each machine"; dim: true; tiny: true }
            Repeater {
                model: layout.app.machines
                Meter { required property var modelData; name: modelData.name; ok: modelData.ok; word: modelData.ok ? "" : modelData.word; share: modelData.memory }
            }
        }

        Panel {
            id: disks
            title: "disks"
            width: layout.boxW
            x: layout.place(disks).x; y: layout.place(disks).y
            Label { visible: layout.app.disks.length === 0; text: "nothing yet"; dim: true }
            Repeater {
                model: layout.app.disks
                Meter { required property var modelData; opacity: layout.st.silent && (modelData.name === "docker vm") === (layout.st.silent === "vm") ? 0.45 : 1; name: modelData.name; ok: modelData.ok; share: modelData.share; total: modelData.total; word: modelData.total ? "" : "not mounted" }
            }
        }

        Panel {
            id: backups
            old: layout.silentSince("host")
            title: "last backups"
            width: layout.boxW
            x: layout.place(backups).x; y: layout.place(backups).y
            Label { visible: layout.app.backups.length === 0; text: "nothing yet"; dim: true }
            Repeater {
                model: layout.app.backups
                Meter {
                    required property var modelData
                    name: modelData.name; ok: modelData.ok
                    word: modelData.running ? "running now" : !modelData.time ? "never" : layout.app.age(modelData.time) + (modelData.failed ? ", failed" : modelData.ok ? "" : ", late")
                }
            }
        }

        Panel {
            id: apps
            old: layout.silentSince("vm")
            title: "apps"
            // apps of several parts get a line each; the ones that are one part share the last
            readonly property var groups: {
                const list = layout.app.apps, one = list.filter(a => a.parts.length === 1)
                const many = list.filter(a => a.parts.length !== 1)
                return one.length ? [...many, { name: many.length ? "others" : "", parts: one.map(a => a.parts[0]) }] : many
            }
            readonly property int total: layout.app.apps.reduce((n, a) => n + a.parts.length, 0)
            readonly property int broken: layout.app.apps.reduce((n, a) => n + a.parts.filter(p => !p.ok).length, 0)
            note: total === 0 ? "" : (broken ? broken + " of " + total + " down" : total + " running") + ", names open the log"
            width: layout.boxW
            x: layout.place(apps).x; y: layout.place(apps).y
            Label { visible: layout.app.apps.length === 0; text: "nothing yet"; dim: true }
            Repeater {
                model: apps.groups
                Item {
                    id: row
                    required property var modelData
                    width: apps.width - Theme.s3 * 2
                    height: Math.max(group.implicitHeight + Theme.s1, parts.implicitHeight)
                    Label {
                        id: group
                        width: 88
                        elide: Text.ElideRight
                        text: row.modelData.name
                        dim: true
                    }
                    Flow {
                        id: parts
                        anchors { left: group.right; leftMargin: Theme.s2; right: parent.right }
                        // names start at fixed places, so they can be read down as columns
                        readonly property real step: width / Math.max(1, Math.floor(width / 136))
                        spacing: 0
                        Label { visible: row.modelData.parts.length === 0; text: "not started"; dim: true }
                        Repeater {
                            model: row.modelData.parts
                            Item {
                                id: part
                                required property var modelData
                                readonly property color tone: !modelData.ok ? Tones.bad : modelData.word === "running" ? Tones.good : Tones.warn
                                width: Math.min(parts.width, Math.ceil((line.implicitWidth + Theme.s2) / parts.step) * parts.step)
                                height: line.implicitHeight + Theme.s1
                                Row {
                                    id: line
                                    spacing: Theme.s2
                                    Rectangle { width: 6; height: 6; anchors.verticalCenter: parent.verticalCenter; color: part.tone }
                                    Link {
                                        // "immich_server" of immich is just "server"
                                        text: part.modelData.name.replace(new RegExp("^" + row.modelData.name + "[_-](?=.)"), "")
                                        readonly property string about: part.modelData.name + ": " + part.modelData.word + (part.modelData.since ? " for " + layout.app.span(layout.app.now - part.modelData.since) : "") + ". opens its log"
                                        onHotChanged: layout.point(this, about)
                                        onActiveFocusChanged: layout.reveal(this)
                                        onClicked: layout.app.run("logs " + part.modelData.name)
                                    }
                                    Label { visible: part.modelData.word !== "running"; text: part.modelData.word; color: part.tone }
                                }
                            }
                        }
                    }
                }
            }
        }

        Panel {
            id: updates
            title: "updates"
            readonly property var u: layout.app.updates
            readonly property var rows: u ? u.rows : []
            // the commands that install what is listed, the ones for everything first
            readonly property var hows: ["update all", "safe update all"].filter(c => rows.some(r => r.how === c))
                .concat(rows.map(r => r.how).filter((c, i, all) => c && !["update all", "safe update all"].includes(c) && all.indexOf(c) === i))
            note: layout.st.checking ? "looking for updates..." : !u ? "" : (rows.length ? rows.length + " waiting, " : "") + "checked " + layout.app.age(u.checked)
            noteTone: rows.length && !layout.st.checking ? Tones.warn : Theme.textDim
            width: layout.boxW
            x: layout.place(updates).x; y: layout.place(updates).y
            Label {
                visible: updates.rows.length === 0
                width: parent.width; wrapMode: Text.Wrap
                text: !updates.u ? "not checked yet" : updates.u.unknown.length ? "nothing found so far" : "everything is on the newest version"
                color: updates.u && !updates.u.unknown.length ? Tones.good : Theme.textDim
            }
            Repeater {
                model: updates.rows
                Item {
                    required property var modelData
                    width: updates.width - Theme.s3 * 2; height: 20
                    Label { id: un; width: Math.min(implicitWidth, parent.width * 0.5); elide: Text.ElideRight; text: modelData.name }
                    // yellow only for the ones "update all" will not simply do
                    Label { anchors { left: un.right; leftMargin: Theme.s3; right: parent.right; baseline: un.baseline } horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: modelData.what; color: /^(safe )?update all$/.test(modelData.how) ? Theme.textDim : Tones.warn; tiny: true }
                }
            }
            Label {
                visible: !!updates.u && updates.u.unknown.length > 0
                width: parent.width; wrapMode: Text.Wrap
                text: updates.u ? "could not check: " + updates.u.unknown.join(", ") : ""
                color: Tones.warn; tiny: true
            }
            Item { visible: updates.rows.length > 0; width: 1; height: Theme.s1 }
            Repeater {
                model: updates.hows
                Doing {
                    required property string modelData
                    words: modelData
                    about: modelData === "update all" ? "apps and containers, backup first" : modelData === "safe update all" ? "full backup, then also ubuntu and proxmox" : "only this one"
                    onClicked: layout.fill(modelData)
                }
            }
        }

        Panel {
            id: activity
            title: "activity"
            property int shown: 12
            readonly property int hidden: Math.max(0, layout.app.events.length - shown)
            note: layout.app.connected ? "requests, downloads, logins" : ""
            width: layout.boxW
            x: layout.place(activity).x; y: layout.place(activity).y
            Label {
                visible: !layout.app.connected
                width: parent.width; wrapMode: Text.Wrap
                text: "get the alerts your phone gets here too: requests, downloads and failed logins"
                dim: true; tiny: true
            }
            Link {
                visible: !layout.app.connected
                enabled: !layout.app.connecting
                text: layout.app.connecting ? "connecting..." : layout.app.connectError !== "" ? "try again" : "connect"
                onHotChanged: layout.point(this, "reads the address of the phone alerts from the server; nothing on it changes")
                onActiveFocusChanged: layout.reveal(this)
                onClicked: layout.app.connectAlerts()
            }
            Label { visible: layout.app.connectError !== ""; width: parent.width; wrapMode: Text.Wrap; text: layout.app.connectError; color: Tones.wrong; tiny: true }
            Label { visible: layout.app.connected && layout.app.events.length === 0; text: "nothing yet"; dim: true }
            Repeater {
                model: layout.app.events.slice(0, activity.shown)
                Item {
                    id: event
                    required property var modelData
                    required property int index
                    // the poster only takes room when it is really there (an old file can be gone)
                    readonly property bool pictured: poster.status === Image.Ready
                    width: activity.width - Theme.s3 * 2
                    height: Math.max(said.implicitHeight, pictured ? poster.height : 0) + (index < layout.app.events.length - 1 ? Theme.s1 : 0)
                    Image {
                        id: poster
                        y: 2
                        width: 40; height: 60
                        visible: event.pictured
                        source: event.modelData.image ? "file://" + encodeURI(event.modelData.image) : ""
                        sourceSize: Qt.size(80, 120)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Column {
                        id: said
                        anchors { left: parent.left; leftMargin: event.pictured ? poster.width + Theme.s2 : 0; right: parent.right }
                        Item {
                            width: parent.width; height: et.implicitHeight
                            Label { id: et; anchors { left: parent.left; right: ea.left; rightMargin: Theme.s2 } elide: Text.ElideRight; text: event.modelData.title; color: Tones.event(event.modelData) }
                            Label { id: ea; anchors { right: parent.right; baseline: et.baseline } text: layout.app.age(event.modelData.time); dim: true; tiny: true }
                        }
                        Label { width: parent.width; visible: text !== ""; maximumLineCount: 4; wrapMode: Text.Wrap; elide: Text.ElideRight; text: event.modelData.text; dim: true; tiny: true }
                    }
                }
            }
            Link {
                visible: activity.hidden > 0 || activity.shown > 12
                text: activity.hidden > 0 ? "show " + activity.hidden + " older" : "show less"
                onActiveFocusChanged: layout.reveal(this)
                onClicked: activity.shown = activity.hidden > 0 ? 1000 : 12
            }
        }

        Panel {
            id: tank
            title: "tank commands"
            width: layout.boxW
            x: layout.place(tank).x; y: layout.place(tank).y
            Label { visible: layout.app.commands.length === 0; text: "nothing yet"; dim: true }
            Repeater {
                model: layout.app.commands
                Doing {
                    required property var modelData
                    // these two only read, so a click runs them
                    readonly property bool reads: ["status", "update"].includes(modelData.words)
                    words: modelData.words.replace(/ ?(NAME|WHAT|\[).*/, "")
                    blank: (modelData.words.match(/(NAME|WHAT)/) || [""])[0].toLowerCase()
                    // the first sentence here, all of it in the bottom line
                    about: { const s = modelData.about.split(/[:.(]/)[0].trim(); return (s.split(" ").length > 2 ? s : modelData.about).toLowerCase() }
                    full: modelData.about
                    onClicked: reads ? layout.app.run(modelData.words) : layout.fill(words, blank)
                }
            }
        }
    }

    Rectangle {   // where you are, when not everything fits
        visible: flick.contentHeight > flick.height + 1
        x: layout.width - 5; width: 2
        y: flick.y + flick.visibleArea.yPosition * flick.height
        height: flick.visibleArea.heightRatio * flick.height
        color: Theme.textDim
    }

    // ---- "tank:" field, as the launcher's "run:" ----
    Rectangle {
        id: bar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 48
        color: Theme.surface
        Rectangle { width: parent.width; height: 2; color: Theme.textDim }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
        Label { id: prompt; anchors { left: parent.left; leftMargin: Theme.s3 + layout.gap; verticalCenter: parent.verticalCenter } text: "tank:"; dim: !input.activeFocus }
        TextInput {
            id: input
            anchors { left: prompt.right; leftMargin: Theme.s2; right: note.visible ? note.left : parent.right; rightMargin: Theme.s3; verticalCenter: parent.verticalCenter }
            activeFocusOnTab: true
            clip: true
            color: Theme.text
            selectionColor: Theme.primary
            selectedTextColor: Theme.textOnPrimary
            font { family: Theme.font; pointSize: Theme.fontSize }
            Keys.onReturnPressed: layout.submit()
            Keys.onEnterPressed: layout.submit()
            Keys.onEscapePressed: text !== "" ? text = "" : layout.app.close()
            cursorDelegate: Rectangle {
                width: 7
                color: Theme.text
                visible: input.activeFocus && blink.on
                Timer {
                    id: blink
                    property bool on: true
                    interval: 530; running: input.activeFocus; repeat: true
                    onTriggered: on = !on
                    onRunningChanged: on = true
                }
            }
            Label {   // the part that is still missing
                visible: layout.incomplete && input.text.endsWith(" ")
                x: input.contentWidth + Theme.s3
                text: layout.needWhat; dim: true; opacity: 0.7
            }
        }
        Label {   // while typing: what the keys do now
            id: note
            anchors { right: parent.right; rightMargin: Theme.s3 + layout.gap; verticalCenter: parent.verticalCenter }
            visible: input.text !== "" && layout.columns > 1
            text: layout.incomplete ? "type a name first" : "enter runs it in a terminal, esc clears"
            dim: true; tiny: true
        }
        Label {   // else: what the thing under the mouse is or does
            anchors { left: prompt.right; leftMargin: Theme.s4 + Theme.s2; right: parent.right; rightMargin: Theme.s3 + layout.gap; verticalCenter: parent.verticalCenter }
            visible: input.text === ""
            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            text: layout.hint !== "" ? layout.hint : layout.columns > 1 ? "type a command, enter runs it. tab goes through everything you can click" : "type a command, enter runs it"
            dim: true; tiny: true
        }
    }
}
