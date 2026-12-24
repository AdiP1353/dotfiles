// "name  ====----  42%": a disk or a machine's memory.

import QtQuick

Item {
    id: m
    property string name: ""
    property string word: ""             // shown in place of the bar when something is wrong
    property real share: 0
    property string total: ""
    property bool ok: true
    property color tone: ok ? Tones.level(share) : Tones.bad

    width: parent ? parent.width : 0
    height: 20

    Label { id: label; width: m.word !== "" ? m.width * 0.6 : Math.min(150, m.width * 0.42); elide: Text.ElideRight; text: m.name; bad: !m.ok }
    Rectangle {
        id: track
        anchors { left: label.right; leftMargin: Theme.s2; right: end.left; rightMargin: Theme.s2; verticalCenter: label.verticalCenter }
        visible: m.word === ""
        height: 4
        color: Theme.outlineVariant
        Rectangle {
            width: Math.round(parent.width * Math.min(1, m.share)); height: parent.height
            color: m.tone
        }
    }
    Label {
        id: end
        anchors { right: parent.right; baseline: label.baseline }
        width: m.word !== "" ? implicitWidth : m.total !== "" ? 116 : 36
        horizontalAlignment: Text.AlignRight
        tiny: true
        color: m.word !== "" || m.share >= 0.75 ? m.tone : Theme.textDim
        text: m.word !== "" ? m.word : Math.round(m.share * 100) + "%" + (m.total ? " of " + m.total : "")
    }
}
