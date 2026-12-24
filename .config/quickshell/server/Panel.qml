// One section: the 2px box, its name on top, then its lines.

import QtQuick

LyBox {
    id: panel
    property string title: ""
    property string note: ""             // small text at the right of the title
    property color noteTone: Theme.textDim
    property string old: ""              // "5 min ago": this part of the server went silent then
    default property alias lines: body.data

    height: body.implicitHeight + head.height + Theme.s3 * 2 + Theme.s2

    Item {
        id: head
        x: Theme.s3; y: Theme.s3
        width: panel.width - Theme.s3 * 2
        height: name.implicitHeight
        Label { id: name; text: panel.title; font.bold: true }
        Label {
            anchors { right: parent.right; left: name.right; leftMargin: Theme.s3; baseline: name.baseline }
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: panel.old ? "as of " + panel.old : panel.note; color: panel.old ? Theme.textDim : panel.noteTone; tiny: true
        }
    }
    Column {
        id: body
        x: Theme.s3
        y: head.y + head.height + Theme.s2
        width: head.width
        opacity: panel.old ? 0.45 : 1
        spacing: Theme.s1
    }
}
