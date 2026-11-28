import QtQuick
import Quickshell.Io

// Ecualizador de 10 bandas con presets (backend: plasmid-eq → EasyEffects/PipeWire). Rango ±12 dB.
Item {
    id: eq
    property bool active: true
    property var gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property string preset: "flat"
    readonly property var freqs: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    implicitWidth: 400; implicitHeight: 190

    JsonProc { id: cur; command: ["plasmid-eq", "get"]; active: eq.active
               onDataChanged: if (data) eq.gains = data }
    JsonProc { id: names; command: ["plasmid-eq", "presets"] }
    Process { id: apply }
    function push() { apply.command = ["plasmid-eq", "set"].concat(gains.map(g => String(Math.round(g * 10) / 10))); apply.running = true }
    function usePreset(n) { preset = n; apply.command = ["plasmid-eq", "preset", n]; apply.running = true; settle.restart() }
    Timer { id: settle; interval: 800; onTriggered: cur.refresh() }

    Row {
        id: bands
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: 130; spacing: 0
        Repeater {
            model: 10
            Item {
                id: band
                required property int index
                width: bands.width / 10; height: bands.height
                readonly property real v: eq.gains[index]
                Rectangle { id: track; anchors { top: parent.top; bottom: lab.top; bottomMargin: 6; horizontalCenter: parent.horizontalCenter }
                    width: 4; radius: 2; color: Theme.line }
                Rectangle { anchors.horizontalCenter: track.horizontalCenter; width: 4; radius: 2; color: Theme.primary
                    y: v >= 0 ? knob.y + knob.height / 2 : track.y + track.height / 2
                    height: Math.abs(knob.y + knob.height / 2 - (track.y + track.height / 2)) }
                Rectangle { id: knob; width: 14; height: 14; radius: 7; color: Theme.primary
                    anchors.horizontalCenter: track.horizontalCenter
                    y: track.y + track.height * (1 - (v + 12) / 24) - height / 2
                    Behavior on y { enabled: !ma.pressed; NumberAnimation { duration: Theme.still ? 0 : 200; easing.type: Easing.OutCubic } } }
                Text { id: lab; anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } color: Theme.onSurfaceVariant
                       font.family: Theme.mono; font.pixelSize: 9; text: eq.freqs[index] }
                MouseArea {
                    id: ma; anchors.fill: parent
                    function set(my) {
                        const f = Math.max(0, Math.min(1, (my - track.y) / track.height))
                        const g = eq.gains.slice(); g[band.index] = Math.round((12 - f * 24) * 2) / 2
                        eq.gains = g
                    }
                    onPressed: mouse => set(mouse.y)
                    onPositionChanged: mouse => { if (pressed) set(mouse.y) }
                    onReleased: { eq.preset = ""; eq.push() }
                }
            }
        }
    }
    Flow {
        anchors { top: bands.bottom; topMargin: 8; left: parent.left; right: parent.right }
        spacing: 6
        Repeater {
            model: names.data || []
            Rectangle {
                required property string modelData
                width: 46; height: 22; radius: 11; color: eq.preset === modelData ? Theme.primary : Theme.soft
                Text { anchors.centerIn: parent; color: eq.preset === modelData ? Theme.onPrimary : Theme.onSurface; font.family: Theme.mono; font.pixelSize: 9; text: modelData }
                MouseArea { anchors.fill: parent; onClicked: eq.usePreset(modelData) }
            }
        }
    }
}
