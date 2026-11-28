import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Vista general de workspaces (3x3) con miniaturas de ventanas (ScreencopyView). Idea: Shanu-Kumawat/quickshell-overview (MIT), reescrito.
// TODO-verificar-API: Hyprland.toplevels / lastIpcObject / ScreencopyView según la versión de Quickshell.
PanelWindow {
    id: w
    readonly property bool shown: Panels.current === "overview"
    property real k: shown ? 1 : 0
    Behavior on k { NumberAnimation { duration: Theme.still ? 0 : 220; easing.type: Easing.OutCubic } }
    visible: k > 0.01
    color: Qt.rgba(0, 0, 0, 0.45 * k)
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "plasmid-overview"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onShownChanged: if (shown) Hyprland.refreshToplevels()

    readonly property var mon: Hyprland.focusedMonitor
    readonly property real mw: mon ? mon.width / (mon.scale || 1) : 1920
    readonly property real mh: mon ? mon.height / (mon.scale || 1) : 1080
    readonly property real cw: Math.min(width / 3 - 40, 460)
    readonly property real ch: cw * mh / mw

    MouseArea { anchors.fill: parent; onClicked: Panels.close() }
    Item {
        anchors.centerIn: parent; width: parent.width; height: parent.height
        opacity: w.k; scale: 0.96 + 0.04 * w.k
        focus: w.shown
        Keys.onEscapePressed: Panels.close()
        Grid {
            anchors.centerIn: parent; columns: 3; spacing: 20
            Repeater {
                model: 9
                Rectangle {
                    id: card
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property bool active: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === wsId
                    width: w.cw; height: w.ch; radius: 16; clip: true
                    color: Theme.glass; border.width: active ? 3 : 1; border.color: active ? Theme.primary : Theme.line
                    Text { x: 10; y: 6; z: 5; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 11; text: card.wsId }
                    MouseArea { anchors.fill: parent; onClicked: { Hyprland.dispatch("workspace " + card.wsId); Panels.close() } }
                    Repeater {
                        model: Hyprland.toplevels
                        Item {
                            required property var modelData
                            readonly property var o: modelData.lastIpcObject
                            visible: o && o.workspace && o.workspace.id === card.wsId
                            x: o && o.at ? o.at[0] * card.width / w.mw : 0
                            y: o && o.at ? o.at[1] * card.height / w.mh : 0
                            width: o && o.size ? o.size[0] * card.width / w.mw : 0
                            height: o && o.size ? o.size[1] * card.height / w.mh : 0
                            ScreencopyView { anchors.fill: parent; captureSource: modelData.wayland; live: false }
                            Rectangle { anchors.fill: parent; color: "transparent"; border.color: Theme.line; radius: 4 }
                            MouseArea { anchors.fill: parent; onClicked: { if (modelData.wayland) modelData.wayland.activate(); Panels.close() } }
                        }
                    }
                }
            }
        }
    }
}
