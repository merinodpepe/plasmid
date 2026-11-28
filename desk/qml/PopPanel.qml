import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Ventana flotante de cristal con apertura animada. place: "center" | "right" | "top".
PanelWindow {
    id: w
    required property string name
    property int pw: 640
    property int ph: 420
    property string place: "center"
    default property alias content: body.data
    readonly property bool shown: Panels.current === name
    property real k: shown ? 1 : 0
    Behavior on k { NumberAnimation { duration: Theme.still ? 0 : Theme.anim; easing.type: Easing.OutCubic } }

    visible: k > 0.01
    color: "transparent"
    implicitWidth: pw
    implicitHeight: ph
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "plasmid-" + name
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    anchors { top: place !== "center"; right: place === "right" }
    margins { top: 58; right: 14 }

    HyprlandFocusGrab {
        windows: [w]
        active: w.shown
        onCleared: if (Panels.current === w.name) Panels.close()
    }

    Rectangle {
        id: body
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.glass
        border.color: Theme.line
        border.width: 1
        opacity: w.k
        scale: 0.94 + 0.06 * w.k
        transformOrigin: w.place === "right" ? Item.TopRight : (w.place === "top" ? Item.Top : Item.Center)
        clip: true
    }
}
