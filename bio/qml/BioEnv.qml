// BioEnv.qml: muestra el entorno bio activo (fichero escrito por `plasmid-bio env`).
// Estilo mínimo; más adelante se usará el tema de Caelestia.
import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property color fondo: "#1e1e2e"
    property color texto: "#dcdcdc"
    property string entorno: "ninguno"

    readonly property string ficheroActivo: Quickshell.env("XDG_RUNTIME_DIR") + "/plasmid/bio-env"

    implicitWidth: etiqueta.implicitWidth + 16
    implicitHeight: 24
    radius: 6
    color: fondo

    FileView {
        id: fichero
        path: root.ficheroActivo
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.entorno = text().trim() || "ninguno"
        onLoadFailed: root.entorno = "ninguno"
    }

    Text {
        id: etiqueta
        anchors.centerIn: parent
        color: root.texto
        font.pixelSize: 12
        text: "bio: " + root.entorno
    }
}
