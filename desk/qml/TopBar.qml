import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import "../core"

// Barra superior de píldoras: izquierda (workspaces + mini-reproductor), centro (hora y tiempo), derecha (bandeja, red, volumen, batería, energía).
Variants {
    model: Quickshell.screens
    PanelWindow {
        id: bar
        required property var modelData
        screen: modelData
        anchors { top: true; left: true; right: true }
        implicitHeight: 48
        color: "transparent"
        WlrLayershell.namespace: "plasmid-bar"

        SystemClock { id: clock; precision: SystemClock.Seconds }
        PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
        readonly property var sink: Pipewire.defaultAudioSink
        readonly property var bat: UPower.displayDevice

        // ── izquierda ──
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            Pill {
                pad: 8; spacing: 5
                Repeater {
                    model: 9
                    Rectangle {
                        required property int index
                        readonly property bool active: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === index + 1
                        readonly property bool used: Hyprland.workspaces.values.some(w => w.id === index + 1)
                        anchors.verticalCenter: parent.verticalCenter
                        height: 14; radius: 7
                        width: active ? 30 : 14
                        color: active ? Theme.primary : (used ? Theme.onSurfaceVariant : Theme.line)
                        Behavior on width { NumberAnimation { duration: Theme.still ? 0 : 180; easing.type: Easing.OutCubic } }
                        MouseArea { anchors.fill: parent; onClicked: Hyprland.dispatch("workspace " + (index + 1)) }
                    }
                }
            }
            Pill {
                visible: Media.title !== ""
                onClicked: Panels.toggle("player")
                Text { color: Theme.primary; font.pixelSize: 14; text: Media.playing ? "♪" : "⏸" }
                Text {
                    width: Math.min(implicitWidth, 220); elide: Text.ElideRight
                    color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 12
                    text: Media.title + (Media.artist ? "  ·  " + Media.artist : "")
                }
                Text { color: Theme.onSurface; font.pixelSize: 14; text: "⏮"
                       MouseArea { anchors.fill: parent; onClicked: Media.player && Media.player.previous() } }
                Text { color: Theme.onSurface; font.pixelSize: 14; text: Media.playing ? "⏸" : "▶"
                       MouseArea { anchors.fill: parent; onClicked: Media.player && Media.player.togglePlaying() } }
                Text { color: Theme.onSurface; font.pixelSize: 14; text: "⏭"
                       MouseArea { anchors.fill: parent; onClicked: Media.player && Media.player.next() } }
            }
        }

        // ── centro ──
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
            spacing: 8
            Pill {
                onClicked: Panels.toggle("center")
                Text { color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 13; font.bold: true
                       text: Qt.formatDateTime(clock.date, "hh:mm:ss") }
                Text { color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 11
                       text: Qt.formatDateTime(clock.date, "ddd d MMM") }
            }
            Pill {
                id: inPill
                visible: inData.data !== null && inData.data.enabled === true && inData.data.status === "on"
                hot: inData.data !== null && inData.data.ppm > 0
                onClicked: Panels.toggle("input")
                JsonProc { id: inData; command: ["plasmid-input", "stats", "today"]; interval: 10000 }
                Text { color: inPill.hot ? Theme.onPrimary : Theme.onSurfaceVariant; font.pixelSize: 12; text: "⌨" }
                Text { color: inPill.hot ? Theme.onPrimary : Theme.onSurface; font.family: Theme.mono; font.pixelSize: 12
                       text: (inData.data ? inData.data.wpm : 0) + " wpm" }
            }
            Pill {
                onClicked: Panels.toggle("center")
                Text { font.pixelSize: 14; text: Weather.icon }
                Text { color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 12
                       text: Weather.ok ? Math.round(Weather.temp) + "°C" : "--" }
            }
        }

        // ── derecha ──
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            Pill {
                visible: SystemTray.items.values.length > 0
                spacing: 6
                Repeater {
                    model: SystemTray.items
                    IconImage {
                        required property var modelData
                        width: 16; height: 16; source: modelData.icon
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => mouse.button === Qt.LeftButton ? modelData.activate() : (modelData.hasMenu && modelData.display(bar, mouse.x, 40))
                        }
                    }
                }
            }
            Pill {
                onClicked: Panels.toggle("net")
                Text { font.pixelSize: 13; text: "📶" }
                Text { font.pixelSize: 13; text: "🎧" }
            }
            Pill {
                onClicked: Panels.toggle("eq")
                Text { color: Theme.onSurface; font.pixelSize: 13; text: bar.sink && bar.sink.audio && bar.sink.audio.muted ? "🔇" : "🔊" }
                Text { color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 12
                       text: bar.sink && bar.sink.audio ? Math.round(bar.sink.audio.volume * 100) + "%" : "--" }
            }
            Pill {
                id: batPill
                visible: bar.bat !== null && bar.bat.isLaptopBattery
                hot: bar.bat !== null && bar.bat.state === UPowerDeviceState.Charging
                onClicked: Panels.toggle("power")
                Text { color: batPill.hot ? Theme.onPrimary : (Microtrack.batteryLow ? Theme.error : Theme.onSurface)
                       font.family: Theme.mono; font.pixelSize: 12
                       text: (bar.bat ? Math.round(bar.bat.percentage * 100) : 0) + "%" }
            }
            Pill {
                onClicked: Panels.toggle("power")
                Text { color: Theme.onSurface; font.pixelSize: 14; text: "⏻" }
            }
        }
    }
}
