// Module.qml del módulo graph: ventana flotante con el grafo de conectividad.
// Se alterna con `qs -p <shell.qml> ipc call graph toggle` (atajo SUPER+SHIFT+G, ver dotfiles/hypr/plasmid/graph.lua).
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property bool abierto: false

    FloatingWindow {
        visible: root.abierto
        title: "Plasmid - grafo"
        implicitWidth: 720
        implicitHeight: 520

        Graph {
            anchors.fill: parent
        }
    }

    IpcHandler {
        target: "graph"

        function toggle(): void { root.abierto = !root.abierto }
        function show(): void { root.abierto = true }
        function hide(): void { root.abierto = false }
    }
}
