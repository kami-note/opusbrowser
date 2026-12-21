import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property bool on: false
    signal toggled()
    width: 18; height: 18; radius: 4
    color: on ? Theme.accent : "#fff"; border.color: on ? Theme.accent : "#c9cdd6"
    Label { anchors.centerIn: parent; visible: parent.on; text: "✓"; color: "#fff"; font.pixelSize: 12; font.bold: true }
    TapHandler { onTapped: parent.toggled() }
}
