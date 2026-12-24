// Stops Quickshell crashing on a right-click at a window's top-left pixel.
// Put one in every window, as a direct child of it: CornerGuard {}
//
// Qt 6.12.1 sends a context-menu event after any right-press that nothing
// took. If that press is at the window's point (0, 0), Qt reads the window's
// keyboard-focus item without checking it exists. A window that never had
// keyboard focus (the bar, menus that don't grab the keyboard) has none, so
// the whole shell segfaults in QQuickItem::mapToScene (the bar sits at the
// screen's top-left corner, so a right-click in that corner did it). This 1px
// area takes right-presses there, so Qt sends no context-menu event. Left
// clicks, hover and scrolling go through as before. Newer Qt (the 6.12 branch
// after 6.12.1) no longer has the bug; this can go once it's installed.

import QtQuick

MouseArea {
    x: 0
    y: 0
    width: 1
    height: 1
    z: 1000000   // above everything else in the window
    acceptedButtons: Qt.RightButton
}
