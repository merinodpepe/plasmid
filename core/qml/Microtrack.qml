pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Cliente de microtrackd: estado compartido para todos los widgets/fondos de Plasmid.
Singleton {
    id: root
    property bool freeze: false
    property bool covered: false
    property bool batteryLow: false
    property bool reduceMotion: false
    property real coverage: 0
    property real heat: 0       // 0..1 según temperatura de CPU
    property real cpuTemp: 0
    property real cpuLoad: 0
    property real ram: 0
    property int workspace: 0
    property string windowClass: ""
    property bool connected: sock.connected

    function apply(line) {
        try {
            const s = JSON.parse(line)
            if (s.ev !== "state") return
            freeze = s.freeze; covered = s.covered; coverage = s.coverage
            batteryLow = s.battery.low; reduceMotion = s.reduce_motion
            heat = s.heat || 0; cpuTemp = s.cpu_temp || 0; cpuLoad = s.cpu_load || 0; ram = s.ram || 0
            workspace = s.workspace; windowClass = s["class"]
        } catch (e) { console.warn("microtrackd: línea inválida", line) }
    }

    Socket {
        id: sock
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/plasmid/microtrackd.sock"
        connected: true
        parser: SplitParser { onRead: data => root.apply(data) }
    }
    // Reconexión si el demonio aún no existe o se reinicia.
    Timer {
        interval: 3000; repeat: true; running: !sock.connected
        onTriggered: { sock.connected = false; sock.connected = true }
    }
}
