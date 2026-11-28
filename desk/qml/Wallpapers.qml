import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Carrusel de fondos inclinado (PathView) + selector de esquema de color de matugen.
PanelWindow {
    id: w
    readonly property bool shown: Panels.current === "wallpapers"
    property real k: shown ? 1 : 0
    Behavior on k { NumberAnimation { duration: Theme.still ? 0 : 280; easing.type: Easing.OutCubic } }
    visible: k > 0.01
    color: "transparent"
    anchors { left: true; right: true; bottom: true }
    implicitHeight: 470
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "plasmid-wallpapers"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    property var files: []
    property string scheme: "scheme-tonal-spot"
    readonly property var schemes: ["scheme-tonal-spot", "scheme-vibrant", "scheme-expressive", "scheme-fidelity", "scheme-monochrome", "scheme-neutral", "scheme-rainbow", "scheme-fruit-salad"]
    readonly property var swatch: ["#a6c8ff", "#ff7bd5", "#ffb86b", "#7ee787", "#c9c9c9", "#9aa5b1", "#ff6b6b", "#ffd166"]

    Process {
        id: lister; command: ["plasmid-wallpaper", "list"]; running: w.shown
        stdout: StdioCollector { onStreamFinished: w.files = text.split("\n").filter(l => l.length > 0) }
    }
    Process { id: setter }
    Process { id: schemeSet }

    Item {
        anchors.fill: parent
        opacity: w.k
        transform: Translate { y: (1 - w.k) * 60 }
        // selector de paleta
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
            height: 40; width: sw.width + 24; radius: 20; color: Theme.glass; border.color: Theme.line
            Row { id: sw; anchors.centerIn: parent; spacing: 10
                Repeater { model: w.schemes
                    Rectangle { required property int index; width: 22; height: 22; radius: 11; color: w.swatch[index]
                        border.width: w.scheme === w.schemes[index] ? 3 : 0; border.color: "white"
                        MouseArea { anchors.fill: parent; onClicked: { w.scheme = w.schemes[index]; schemeSet.command = ["plasmid-wallpaper", "scheme", w.scheme]; schemeSet.running = true } } } } }
        }
        PathView {
            id: pv
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 70; bottom: parent.bottom }
            model: w.files
            pathItemCount: 7
            preferredHighlightBegin: 0.5; preferredHighlightEnd: 0.5
            highlightRangeMode: PathView.StrictlyEnforceRange
            snapMode: PathView.SnapOneItem
            path: Path {
                startX: -120; startY: pv.height / 2
                PathAttribute { name: "z"; value: 0 }
                PathAttribute { name: "sc"; value: 0.62 }
                PathLine { x: pv.width / 2; y: pv.height / 2 }
                PathAttribute { name: "z"; value: 10 }
                PathAttribute { name: "sc"; value: 1.0 }
                PathLine { x: pv.width + 120; y: pv.height / 2 }
                PathAttribute { name: "z"; value: 0 }
                PathAttribute { name: "sc"; value: 0.62 }
            }
            delegate: Item {
                required property string modelData
                required property int index
                width: 340; height: 300
                z: PathView.z; scale: PathView.sc
                opacity: 0.55 + 0.45 * PathView.sc
                Rectangle {
                    anchors.fill: parent; radius: 10; clip: true; color: Theme.surfaceHigh
                    border.width: parent.PathView.isCurrentItem ? 3 : 0; border.color: Theme.primary
                    // inclinación (paralelogramo) como en la referencia
                    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0.22 * 150, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    Image { anchors.fill: parent; source: "file://" + modelData; fillMode: Image.PreserveAspectCrop; asynchronous: true
                            sourceSize.width: 680; sourceSize.height: 600 }
                }
                MouseArea { anchors.fill: parent; onClicked: {
                    if (pv.currentIndex !== index) { pv.currentIndex = index; return }
                    setter.command = ["plasmid-wallpaper", "set", modelData]; setter.running = true; Panels.close() } }
            }
        }
    }
}
