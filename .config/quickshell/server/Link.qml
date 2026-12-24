// A word you can click: the accent with a thin line under it. Hover makes it
// bright; keyboard focus (Tab) also makes the line 2px, in the accent.

import QtQuick

Label {
    id: l
    readonly property bool hot: area.containsMouse || activeFocus
    signal clicked()

    color: !enabled ? Theme.textDim : hot ? Theme.text : Theme.primary
    scale: area.pressed && Theme.motion ? 0.96 : 1
    activeFocusOnTab: true
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()

    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.baseline; topMargin: 3 }
        visible: l.enabled
        height: l.activeFocus ? 2 : 1
        color: l.activeFocus ? Theme.primary : l.color
        opacity: l.hot ? 1 : 0.4
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: l.clicked() }
}
