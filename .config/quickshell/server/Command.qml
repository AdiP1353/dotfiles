// A tank command you can run: "$ update all" in the accent on a filled strip,
// so it never looks like plain text. Hover and keyboard focus fill it with the
// accent. `blank` is the part you still have to type (name). Word-links: Link.qml.

import QtQuick

Rectangle {
    id: c
    property string words: ""
    property string blank: ""
    readonly property bool hot: area.containsMouse || activeFocus
    signal clicked()

    implicitWidth: row.implicitWidth + Theme.s2 * 2
    implicitHeight: 22
    color: hot ? Theme.primary : Theme.surfaceContainerHigh
    scale: area.pressed && Theme.motion ? 0.96 : 1
    activeFocusOnTab: true
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.s2
        Label { text: "$"; color: c.hot ? Theme.textOnPrimary : Theme.textDim }
        Label { text: c.words; color: c.hot ? Theme.textOnPrimary : Theme.primary }
        Label { visible: text !== ""; text: c.blank; color: c.hot ? Theme.textOnPrimary : Theme.textDim; opacity: 0.7 }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
}
