import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: b
    property bool primary: false
    implicitHeight: 34
    leftPadding: 16; rightPadding: 16
    background: Rectangle {
        radius: 5
        color: b.primary ? (b.down ? "#1465c8" : b.hovered ? "#2f8bf5" : Theme.accent) : (b.hovered ? Theme.accentSoft : "#fff")
        border.color: b.primary ? "transparent" : Theme.accent
    }
    contentItem: Label { text: b.text; color: b.primary ? "#fff" : Theme.accent; font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
}
