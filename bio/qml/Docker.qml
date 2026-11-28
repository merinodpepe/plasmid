import QtQuick
import Quickshell
import Quickshell.Io

// Docker.qml: contenedores en marcha, leídos de `plasmid-docker status` cada 15 s.
// Clic: abre el gestor visual (plasmid-docker ui). Estilo del módulo bio (provisional).
Rectangle {
    id: root

    property color fondo: "#1e1e2e"
    property color texto: "#dcdcdc"
    property int enMarcha: 0
    property bool daemonOk: false

    implicitWidth: etiqueta.implicitWidth + 16
    implicitHeight: 24
    radius: 6
    color: ma.containsMouse ? Qt.lighter(fondo, 1.3) : fondo
    opacity: daemonOk ? 1.0 : 0.6

    function interpreta(txt) {
        try {
            const d = JSON.parse(txt)
            root.enMarcha = d.running || 0
            root.daemonOk = d.daemon_ok === true
        } catch (e) {
            root.enMarcha = 0
            root.daemonOk = false
        }
    }

    // TODO-verificar-API (Quickshell): StdioCollector y su señal streamFinished con `text`.
    Process {
        id: sondeo
        command: ["plasmid-docker", "status"]
        stdout: StdioCollector {
            onStreamFinished: root.interpreta(this.text)
        }
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!sondeo.running) sondeo.running = true
    }

    Text {
        id: etiqueta
        anchors.centerIn: parent
        color: root.texto
        font.pixelSize: 12
        text: root.daemonOk ? ("docker: " + root.enMarcha) : "docker: sin acceso"
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Quickshell.execDetached(["plasmid-docker", "ui"])
    }
}
