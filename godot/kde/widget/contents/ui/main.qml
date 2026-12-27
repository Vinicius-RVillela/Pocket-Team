// Quem está trabalhando no Pocket Team. Pergunta ao comando `pocket`, que lê a chave sozinho.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: raiz
    property var estado: ({aberto: false, trabalhando: 0, esperando: 0, salas: []})
    readonly property string comando: "\"$HOME/.local/bin/pocket\" --estado"

    toolTipMainText: "Pocket Team"
    toolTipSubText: !estado.aberto ? "Fechado" : estado.trabalhando + " trabalhando, " + estado.esperando + " esperando você"

    P5Support.DataSource {
        id: fonte
        engine: "executable"
        interval: 0
        onNewData: (nome, dados) => {
            try { raiz.estado = JSON.parse(dados.stdout) } catch (e) {}
            disconnectSource(nome)
        }
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: fonte.connectSource(raiz.comando) }

    compactRepresentation: MouseArea {
        onClicked: raiz.expanded = !raiz.expanded
        Layout.minimumWidth: linha.implicitWidth
        RowLayout {
            id: linha
            anchors.centerIn: parent
            Kirigami.Icon { source: "pocket-team"; Layout.preferredWidth: Kirigami.Units.iconSizes.small; Layout.preferredHeight: Kirigami.Units.iconSizes.small; opacity: raiz.estado.aberto ? 1 : 0.4 }
            PC.Label {
                visible: raiz.estado.aberto
                text: raiz.estado.esperando > 0 ? raiz.estado.trabalhando + " !" : raiz.estado.trabalhando
            }
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumHeight: Kirigami.Units.gridUnit * 8
        PC.Label { text: raiz.toolTipSubText; font.bold: true; Layout.margins: Kirigami.Units.smallSpacing }
        Repeater {
            model: raiz.estado.salas
            PC.Label {
                Layout.leftMargin: Kirigami.Units.smallSpacing
                textFormat: Text.PlainText
                text: modelData.nome + ": " + modelData.trabalhando + " trabalhando" + (modelData.chamando ? ", precisa de você" : "")
            }
        }
        Item { Layout.fillHeight: true }
    }
}
