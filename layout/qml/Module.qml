import QtQuick
import Quickshell
import Quickshell.Io

// Módulo layout: editor visual de layouts de ventanas (plasmid-layout).
// Se abre con: qs -p ~/.config/quickshell/plasmid/core/shell.qml ipc call layout toggle
Scope {
    id: root
    property bool open: false

    IpcHandler {
        target: "layout"
        function toggle(): void { root.open = !root.open }
        function show(): void { root.open = true }
        function hide(): void { root.open = false }
    }

    LayoutEditor {
        shown: root.open
        onCloseRequested: root.open = false
    }
}
