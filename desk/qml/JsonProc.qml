import QtQuick
import Quickshell.Io

// Ejecuta un comando que imprime JSON y deja el resultado en `data`. interval>0 => sondeo periódico.
Item {
    id: r
    property var command: []
    property var data: null
    property int interval: 0
    property bool active: true
    function refresh() { if (!p.running) p.running = true }
    Process {
        id: p
        command: r.command
        stdout: StdioCollector {
            onStreamFinished: { try { r.data = JSON.parse(text) } catch (e) { console.warn("JsonProc:", r.command[0], "salida no JSON") } }
        }
    }
    Timer {
        interval: Math.max(1, r.interval); repeat: true
        running: r.active && r.interval > 0; triggeredOnStart: true
        onTriggered: r.refresh()
    }
}
