// Slurm.qml: contador y lista de jobs leídos de $XDG_RUNTIME_DIR/plasmid/slurm.json.
// Estilo mínimo; más adelante se usará el tema de Caelestia.
import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property color fondo: "#1e1e2e"
    property color texto: "#dcdcdc"
    property bool disponible: true
    property var jobs: []
    readonly property int total: jobs.length
    readonly property string ficheroJson: Quickshell.env("XDG_RUNTIME_DIR") + "/plasmid/slurm.json"

    implicitWidth: columna.implicitWidth + 16
    implicitHeight: columna.implicitHeight + 8
    radius: 6
    color: fondo

    function interpreta(contenido) {
        try {
            var datos = JSON.parse(contenido);
            root.disponible = datos.disponible !== false;
            root.jobs = datos.jobs || [];
        } catch (e) {
            root.disponible = false;
            root.jobs = [];
        }
    }

    FileView {
        id: fichero
        path: root.ficheroJson
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.interpreta(text())
        onLoadFailed: root.interpreta("")
    }

    Column {
        id: columna
        anchors.centerIn: parent
        spacing: 2

        Text {
            color: root.texto
            font.pixelSize: 12
            text: root.disponible ? ("SLURM: " + root.total + " jobs") : "SLURM: sin squeue"
        }

        Repeater {
            model: root.jobs
            delegate: Text {
                required property var modelData
                color: root.texto
                font.pixelSize: 11
                text: modelData.id + "  " + modelData.nombre + "  " + modelData.estado
            }
        }
    }
}
