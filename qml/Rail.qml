import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Trilho lateral de ícones: Perfis / Navegador.
Rectangle {
    id: rail
    property int page: 0          // página atual (0 = perfis, 1 = navegador)
    property int tabCount: 0      // abas abertas (selo vermelho)
    signal selected(int pg)
    color: "#fff"
    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }
    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 12; anchors.bottomMargin: 12
        spacing: 6
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 15; color: Theme.accent
            Label { anchors.centerIn: parent; text: "O"; color: "#fff"; font.bold: true; font.pixelSize: 14 }
        }
        Rectangle { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: 28; Layout.preferredHeight: 1; color: Theme.line; Layout.topMargin: 6; Layout.bottomMargin: 6 }
        Repeater {
            model: [{ g: "▤", tip: "Perfis", pg: 0 }, { g: "◎", tip: "Navegador", pg: 1 }]
            delegate: Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 6
                color: page === modelData.pg ? Theme.soft : (railHover.hovered ? "#fafbfc" : "transparent")
                Label { anchors.centerIn: parent; text: modelData.g; font.pixelSize: 18; color: page === modelData.pg ? Theme.accent : Theme.dim }
                Rectangle {
                    visible: modelData.pg === 1 && tabCount > 0
                    anchors.top: parent.top; anchors.right: parent.right; anchors.topMargin: -2; anchors.rightMargin: -2
                    width: 16; height: 16; radius: 8; color: Theme.danger
                    Label { anchors.centerIn: parent; text: tabCount; color: "#fff"; font.pixelSize: 9; font.bold: true }
                }
                HoverHandler { id: railHover }
                ToolTip.visible: railHover.hovered; ToolTip.text: modelData.tip
                TapHandler { onTapped: rail.selected(modelData.pg) }
            }
        }
        Item { Layout.fillHeight: true }
    }
}
