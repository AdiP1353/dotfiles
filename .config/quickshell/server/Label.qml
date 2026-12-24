// Text of the window. Always plain: app names and messages come from outside.

import QtQuick

Text {
    property bool dim: false
    property bool bad: false
    property bool tiny: false
    textFormat: Text.PlainText
    color: bad ? Tones.bad : dim ? Theme.textDim : Theme.text
    font { family: Theme.font; pointSize: tiny ? Theme.small : Theme.fontSize }
}
