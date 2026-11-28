import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire

// Energía y pantalla: batería, brillo, volumen, perfil de energía, resolución y acciones de sesión.
PopPanel {
    id: p
    name: "power"; pw: 380; ph: 640; place: "right"
    readonly property var bat: UPower.displayDevice
    readonly property var sink: Pipewire.defaultAudioSink
    property int bright: 50
    property string profile: "balanced"
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
    JsonProc { id: disp; command: ["plasmid-display", "list"]; active: p.shown }
    Process { id: sh; stdout: StdioCollector { onStreamFinished: { const n = parseInt(text); if (!isNaN(n) && sh.command[1] === "brightness") p.bright = n } } }
    Process { id: act }
    function run(a) { act.command = a; act.running = true }
    onShownChanged: if (shown) { sh.command = ["plasmid-display", "brightness"]; sh.running = true; disp.refresh() }

    component Slider: Item {
        id: s
        property real value: 0   // 0..1
        property string icon: ""
        signal moved(real v)
        width: parent.width; height: 34
        Text { id: ic; text: s.icon; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
        Rectangle { id: tr; x: 30; width: parent.width - 30; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: Theme.line
            Rectangle { width: parent.width * s.value; height: 8; radius: 4; color: Theme.primary } }
        MouseArea { anchors.fill: parent
            function at(mx) { return Math.max(0, Math.min(1, (mx - tr.x) / tr.width)) }
            onPressed: mouse => s.moved(at(mouse.x))
            onPositionChanged: mouse => { if (pressed) s.moved(at(mouse.x)) } }
    }

    Column {
        anchors { fill: parent; margins: 22 }
        spacing: 16
        Row { spacing: 18
            Gauge { width: 110; height: 110; stroke: 10; tint: p.bat && p.bat.state === UPowerDeviceState.Charging ? Theme.secondary : Theme.primary
                    value: p.bat ? p.bat.percentage * 100 : 0; label: p.bat && p.bat.state === UPowerDeviceState.Charging ? "CARGANDO" : "BATERÍA" }
            Column { anchors.verticalCenter: parent.verticalCenter; spacing: 4
                Text { color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 13
                       text: p.bat && p.bat.timeToEmpty > 0 ? Math.round(p.bat.timeToEmpty / 60) + " min restantes" : (p.bat && p.bat.timeToFull > 0 ? Math.round(p.bat.timeToFull / 60) + " min para cargar" : "—") }
                Text { color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 11; text: "Perfil: " + p.profile } }
        }
        Slider { icon: "☀️"; value: p.bright / 100; onMoved: v => { p.bright = Math.round(v * 100); sh.command = ["plasmid-display", "brightness", p.bright + "%"]; sh.running = true } }
        Slider { icon: "🔊"; value: p.sink && p.sink.audio ? p.sink.audio.volume : 0
                 onMoved: v => { if (p.sink && p.sink.audio) p.sink.audio.volume = v } }
        Row { spacing: 8
            Repeater {
                model: [{ n: "Ahorro", id: "power-saver" }, { n: "Equilibrado", id: "balanced" }, { n: "Rendimiento", id: "performance" }]
                Rectangle { width: 104; height: 32; radius: 16; color: p.profile === modelData.id ? Theme.primary : Theme.soft
                    Text { anchors.centerIn: parent; color: p.profile === modelData.id ? Theme.onPrimary : Theme.onSurface; font.family: Theme.mono; font.pixelSize: 11; text: modelData.n }
                    MouseArea { anchors.fill: parent; onClicked: { p.profile = modelData.id; p.run(["powerprofilesctl", "set", modelData.id]) } } }
            }
        }
        Text { color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 10; text: "RESOLUCIÓN" + (disp.data ? "  ·  " + disp.data.current : "") }
        Flow { width: parent.width; spacing: 6
            Repeater {
                model: disp.data ? disp.data.modes.slice(0, 6) : []
                Rectangle { width: 108; height: 26; radius: 13; color: disp.data.current === modelData.replace("Hz", "") + "Hz" ? Theme.primary : Theme.soft
                    Text { anchors.centerIn: parent; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 10; text: modelData }
                    MouseArea { anchors.fill: parent; onClicked: { p.run(["plasmid-display", "set", modelData]); disp.refresh() } } }
            }
        }
        Item { width: 1; height: 6 }
        Row { spacing: 8
            Repeater {
                model: [{ i: "🔒", c: ["plasmid-lock"] }, { i: "🌙", c: ["systemctl", "suspend"] }, { i: "🔄", c: ["systemctl", "reboot"] }, { i: "⏻", c: ["systemctl", "poweroff"] }]
                Rectangle { width: 74; height: 44; radius: 14; color: Theme.soft
                    Text { anchors.centerIn: parent; font.pixelSize: 18; text: modelData.i }
                    MouseArea { anchors.fill: parent; onClicked: { Panels.close(); p.run(modelData.c) } } }
            }
        }
    }
}
