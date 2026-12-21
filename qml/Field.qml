import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

TextField {
    id: f
    color: Theme.fg; placeholderTextColor: "#a8adb7"; selectByMouse: true; font.pixelSize: 13
    leftPadding: 12; implicitHeight: 34
    background: Rectangle { radius: 5; color: "#fff"; border.color: f.activeFocus ? Theme.accent : "#d9dce3" }
}
