import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Página de perfis: pastas, filtros, tabela e ações em lote. `app` = janela principal (estado e diálogos).
ColumnLayout {
    required property var app
    spacing: 0

    // abas de pastas
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        color: "#fff"
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
        Row {
            anchors.fill: parent
            anchors.leftMargin: 20
            spacing: 28
            Repeater {
                model: app.folderTabs
                delegate: Item {
                    width: folderLabel.implicitWidth; height: 48
                    readonly property bool sel: app.folderFilter === modelData.name
                    Label { id: folderLabel; anchors.verticalCenter: parent.verticalCenter; text: modelData.label; font.pixelSize: 14; font.weight: sel ? Font.DemiBold : Font.Normal; color: sel ? Theme.fg : Theme.dim }
                    Rectangle { visible: sel; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent }
                    TapHandler { onTapped: app.folderFilter = modelData.name }
                    TapHandler { acceptedButtons: Qt.RightButton; enabled: modelData.name !== ""; onTapped: app.showFolderMenu(modelData.name) }
                }
            }
            Item {
                width: addFolderLabel.implicitWidth; height: 48
                Label { id: addFolderLabel; anchors.verticalCenter: parent.verticalCenter; text: "＋  Criar pasta"; font.pixelSize: 14; color: Theme.dim }
                TapHandler { onTapped: app.openFolderDialog() }
            }
        }
    }

    // barra de ferramentas
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 20; Layout.rightMargin: 20; Layout.topMargin: 14; Layout.bottomMargin: 14
        spacing: 10
        Label { text: "Total: " + app.profilesModel.count; color: Theme.fg; font.pixelSize: 14; font.weight: Font.Medium }
        Label { text: "●  " + app.tabsModel.count + (app.tabsModel.count === 1 ? " aba aberta" : " abas abertas"); color: app.tabsModel.count ? "#16a34a" : Theme.dim; font.pixelSize: 13 }
        Item { Layout.fillWidth: true }
        Btn {
            text: app.tagFilter ? "Tag: " + app.tagFilter + "  ✕" : "Tags"
            onClicked: app.tagFilter ? app.tagFilter = "" : tagPopup.open()
            Popup {
                id: tagPopup
                y: parent.height + 6
                padding: 12
                width: 320
                background: Rectangle { radius: 8; color: "#fff"; border.color: Theme.line }
                contentItem: Flow {
                    spacing: 6
                    Label { visible: app.allTags().length === 0; text: "Nenhuma tag ainda. Adicione tags ao criar ou editar um perfil."; color: Theme.dim; font.pixelSize: 12; wrapMode: Text.WordWrap; width: 290 }
                    Repeater {
                        model: tagPopup.opened ? app.allTags() : []
                        delegate: Chip {
                            label: modelData; st: app.tagStyle(modelData)
                            TapHandler { onTapped: { app.tagFilter = modelData; tagPopup.close() } }
                        }
                    }
                }
            }
        }
        Field {
            Layout.preferredWidth: 300
            placeholderText: "Buscar por nome ou ID"
            onTextChanged: app.search = text
        }
        Btn { text: "Perfil rápido"; onClicked: app.quickProfile(); ToolTip.visible: hovered; ToolTip.text: "Perfil temporário: sem dados salvos, some ao fechar as abas" }
        Btn { primary: true; text: "Criar perfil"; onClicked: app.openProfileDialog("") }
    }

    // ações em lote
    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 20; Layout.rightMargin: 20
        Layout.preferredHeight: app.selCount > 0 ? 46 : 0
        visible: app.selCount > 0
        radius: 6; color: Theme.accentSoft; border.color: "#b6dbff"
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 10; spacing: 8
            Label { text: app.selCount + (app.selCount === 1 ? " perfil selecionado" : " perfis selecionados"); color: Theme.fg; font.pixelSize: 13; font.weight: Font.Medium }
            Item { Layout.fillWidth: true }
            Btn { text: "Mover para pasta"; implicitHeight: 30; onClicked: app.showMoveMenu() }
            Btn { text: "Adicionar tag"; implicitHeight: 30; onClicked: app.openBulkTagDialog() }
            Btn { text: "Excluir"; implicitHeight: 30; onClicked: app.askBulkDelete() }
            Btn { text: "Limpar seleção"; implicitHeight: 30; onClicked: app.clearSel() }
        }
    }
    Item { Layout.preferredHeight: app.selCount > 0 ? 10 : 0 }

    // tabela
    Item {
        id: table
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.leftMargin: 20; Layout.rightMargin: 20
        readonly property real wTitle: Math.max(360, width * 0.40)
        readonly property real wDesc: width * 0.24
        readonly property real wFolder: width * 0.12

        Rectangle { // cabeçalho
            id: head
            width: parent.width; height: 44; color: "#fff"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            Row {
                anchors.fill: parent
                Item { width: 44; height: parent.height; Check { anchors.centerIn: parent; on: app.allVisibleSelected(); onToggled: app.toggleAllVisible() } }
                Label { width: table.wTitle; anchors.verticalCenter: parent.verticalCenter; leftPadding: 0; text: "Título  ·  ordenado por criação ↓"; color: Theme.fg; font.pixelSize: 13; font.weight: Font.Medium }
                Label { width: table.wDesc; anchors.verticalCenter: parent.verticalCenter; text: "Descrição"; color: Theme.fg; font.pixelSize: 13; font.weight: Font.Medium }
                Label { width: table.wFolder; anchors.verticalCenter: parent.verticalCenter; text: "Pasta"; color: Theme.fg; font.pixelSize: 13; font.weight: Font.Medium }
                Label { anchors.verticalCenter: parent.verticalCenter; text: "Tags"; color: Theme.fg; font.pixelSize: 13; font.weight: Font.Medium }
            }
        }

        ListView {
            anchors.top: head.bottom; anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            model: app.rows
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            delegate: Rectangle {
                width: ListView.view.width; height: 64
                color: app.selected[modelData.id] ? "#f2f8ff" : (rowHover.hovered ? "#fafbfc" : "#fff")
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
                HoverHandler { id: rowHover }
                TapHandler { acceptedButtons: Qt.RightButton; onTapped: app.showRowMenu(modelData.id, modelData.name) }   // botão direito na linha = mesmo menu do ⋮
                TapHandler { onDoubleTapped: app.startProfile(modelData.id) }

                Row {
                    anchors.fill: parent
                    Item { width: 44; height: parent.height; Check { anchors.centerIn: parent; on: !!app.selected[modelData.id]; onToggled: app.toggleSel(modelData.id) } }
                    // título
                    Item {
                        width: table.wTitle; height: parent.height
                        Rectangle {
                            id: av
                            x: 0; anchors.verticalCenter: parent.verticalCenter
                            width: 34; height: 34; radius: 17; color: modelData.color
                            Label { anchors.centerIn: parent; text: modelData.name.charAt(0).toUpperCase(); color: "#fff"; font.bold: true; font.pixelSize: 15 }
                        }
                        Column {
                            anchors.left: av.right; anchors.leftMargin: 10
                            anchors.right: startBtn.left; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Row {
                                width: parent.width; spacing: 6
                                Label { width: Math.min(implicitWidth, parent.width - engChip.width - 6); text: modelData.name; elide: Text.ElideRight; color: Theme.fg; font.pixelSize: 14; font.weight: Font.Medium }
                                Chip { id: engChip; anchors.verticalCenter: parent.verticalCenter; implicitHeight: 18; label: modelData.engine === "chrome" ? "Chrome" : "Leve"
                                       st: modelData.engine === "chrome" ? Theme.tagStyles[1] : ["#f3f4f6", "#e1e4ea", "#6b7280"] }
                            }
                            Label {
                                width: parent.width; elide: Text.ElideRight; font.pixelSize: 12
                                text: modelData.open > 0 ? "● " + modelData.open + (modelData.open === 1 ? " aba aberta" : " abas abertas") : app.ago(modelData.lastOpened)
                                color: modelData.open > 0 ? "#16a34a" : Theme.dim
                            }
                        }
                        Rectangle {
                            id: startBtn
                            anchors.right: kebab.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            width: 32; height: 32; radius: 4
                            readonly property bool on: modelData.open > 0
                            color: on ? "#ffecec" : (startHover.hovered ? Theme.accentSoft : "#fff")
                            border.color: on ? Theme.danger : Theme.accent
                            Label { anchors.centerIn: parent; text: startBtn.on ? "■" : "▶"; font.pixelSize: 13; color: startBtn.on ? Theme.danger : Theme.accent }
                            HoverHandler { id: startHover }
                            ToolTip.visible: startHover.hovered; ToolTip.text: startBtn.on ? "Fechar abas do perfil" : "Abrir perfil"
                            TapHandler { onTapped: startBtn.on ? app.stopProfile(modelData.id) : app.startProfile(modelData.id) }
                        }
                        Rectangle {
                            id: kebab
                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                            width: 28; height: 32; radius: 4; color: kebabHover.hovered ? Theme.soft : "transparent"
                            Label { anchors.centerIn: parent; text: "⋮"; font.pixelSize: 18; color: Theme.dim }
                            HoverHandler { id: kebabHover }
                            TapHandler { onTapped: app.showRowMenu(modelData.id, modelData.name) }
                        }
                    }
                    // descrição
                    Label {
                        width: table.wDesc - 12; height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.description; color: Theme.dim; font.pixelSize: 12
                        wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                    }
                    Item { width: 12; height: 1 }
                    // pasta
                    Label {
                        width: table.wFolder; height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.folder ? "🗀  " + modelData.folder : "Sem pasta"; color: modelData.folder ? Theme.fg : Theme.dim; font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    // tags
                    Row {
                        height: parent.height
                        spacing: 6
                        Repeater {
                            model: modelData.tags
                            delegate: Chip { anchors.verticalCenter: parent.verticalCenter; label: modelData; st: app.tagStyle(modelData) }
                        }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                visible: app.rows.length === 0
                spacing: 8
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: app.profilesModel.count === 0 ? "Crie seu primeiro perfil" : "Nenhum perfil encontrado"; font.pixelSize: 20; font.weight: Font.DemiBold; color: Theme.fg }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Cada perfil guarda login, cookies e cache separados."; font.pixelSize: 13; color: Theme.dim }
            }
        }
    }
}
