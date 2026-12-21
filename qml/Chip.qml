import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property string label
    property var st: Theme.tagStyles[0]
    implicitHeight: 22; implicitWidth: chipText.implicitWidth + 16
    radius: 4; color: st[0]; border.color: st[1]
    Label { id: chipText; anchors.centerIn: parent; text: parent.label; color: parent.st[2]; font.pixelSize: 12 }
}
