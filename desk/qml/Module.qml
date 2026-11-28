import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Escritorio Plasmid: barra, paneles de cristal, fondos, bloqueo, overview. IPC: `qs ... ipc call desk toggle <panel>`.
Scope {
    TopBar {}
    CenterPanel {}
    ScreenTime {}
    InputStats {}
    NetRadial {}
    EqPanel {}
    PlayerExpanded {}
    Wallpapers {}
    PowerPanel {}
    Overview {}
    LockScreen {}

    IpcHandler {
        target: "desk"
        function toggle(name: string): void { Panels.toggle(name) }
        function closeAll(): void { Panels.close() }
        function lock(): void { Panels.close(); Panels.locked = true }
    }
}
