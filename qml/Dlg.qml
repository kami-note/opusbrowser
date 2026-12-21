import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: dlgBase
    anchors.centerIn: parent
    modal: true
    background: Rectangle { radius: 10; color: "#fff"; border.color: Theme.line }
    header: Label { text: parent.title; color: Theme.fg; font.pixelSize: 16; font.bold: true; padding: 18; bottomPadding: 4 }
    property string okText: "Salvar"
    property string cancelText: "Cancelar"
    footer: Item {
        implicitHeight: 58
        RowLayout {
            anchors.fill: parent; anchors.margins: 14; spacing: 8
            Item { Layout.fillWidth: true }
            Btn { text: dlgBase.cancelText; onClicked: dlgBase.reject() }
            Btn { primary: true; text: dlgBase.okText; onClicked: dlgBase.accept() }
        }
    }
}
