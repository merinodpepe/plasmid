import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"

// Fondo animado. Normal: hélice de ADN. Modo Programación: dragón ASCII (off/save/full).
// Capa Bottom (por encima de awww, por debajo de las ventanas).
Scope {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string rt: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    property string mode: "normal"
    property string dragonLevel: "off"
    property bool powerSave: false
    property color cPrimary: "#a6c8ff"
    property color cSecondary: "#bcc7dc"
    property color cTertiary: "#dabce2"
    property color cSurface: "#111418"
    property real t: 0
    property string dragonText: ""

    readonly property int fps: mode === "prog" ? (dragonLevel === "full" ? 12 : dragonLevel === "save" ? 4 : 0)
                                               : (powerSave ? 0 : 30)
    readonly property bool animate: fps > 0 && !Microtrack.freeze

    function parseConf(txt) {
        const lines = txt.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const kv = lines[i].split("=")
            if (kv[0] === "DRAGON") dragonLevel = kv[1].trim()
            if (kv[0] === "POWER_SAVE") powerSave = kv[1].trim() === "1"
        }
    }
    function parseColors(txt) {
        try {
            const c = JSON.parse(txt)
            cPrimary = c.primary; cSecondary = c.secondary; cTertiary = c.tertiary; cSurface = c.surface
        } catch (e) {}
    }

    FileView { path: root.rt + "/plasmid/mode"; watchChanges: true; onFileChanged: reload()
        onLoaded: root.mode = text().trim() === "prog" ? "prog" : "normal"
        onLoadFailed: root.mode = "normal" }
    FileView { path: root.home + "/.config/plasmid/config.env"; watchChanges: true; onFileChanged: reload()
        onLoaded: root.parseConf(text()) }
    FileView { path: root.home + "/.cache/plasmid/colors.json"; watchChanges: true; onFileChanged: reload()
        onLoaded: root.parseColors(text()) }
    FileView { path: root.home + "/.local/share/plasmid/visual/dragon.txt"
        onLoaded: root.dragonText = text() }

    Timer {
        interval: root.fps > 0 ? 1000 / root.fps : 1000
        running: root.animate; repeat: true
        onTriggered: root.t += interval / 1000
    }

    Image { id: maskImg; visible: false; smooth: false; cache: true
        source: "file://" + root.home + "/.local/share/plasmid/visual/dragon-mask.png" }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "plasmid-bg"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            // En ahorro y modo normal, manda el fondo estático de awww.
            visible: !(root.mode === "normal" && root.powerSave)

            Rectangle { anchors.fill: parent; color: root.cSurface; visible: root.mode === "prog" }

            ShaderEffect {
                anchors.fill: parent
                visible: root.mode === "normal"
                property real time: root.t
                property vector2d resolution: Qt.vector2d(width, height)
                property color cPrimary: root.cPrimary
                property color cSecondary: root.cSecondary
                property color cTertiary: root.cTertiary
                property color cSurface: root.cSurface
                fragmentShader: Qt.resolvedUrl("shaders/helix.frag.qsb")
            }

            Item {
                id: dragonBox
                visible: root.mode === "prog"
                anchors.fill: parent   // la rejilla de la máscara cubre toda la pantalla (16:9)

                ShaderEffect {
                    anchors.fill: parent
                    visible: root.dragonLevel !== "off" && maskImg.status === Image.Ready
                    property variant mask: maskImg
                    property real time: root.t
                    property real level: root.dragonLevel === "full" ? 2 : 1
                    property vector2d grid: Qt.vector2d(maskImg.sourceSize.width, maskImg.sourceSize.height)
                    // Boca del dragón en dragon.txt (columna) y largo del chorro: ver visual/share/dragon.regions.json
                    property real fireX: 90
                    property real fireLen: 150
                    property real fireDir: 1
                    property color cPrimary: root.cPrimary
                    property color cSecondary: root.cSecondary
                    property color cTertiary: root.cTertiary
                    property color cSurface: root.cSurface
                    fragmentShader: Qt.resolvedUrl("shaders/dragon.frag.qsb")
                }
                // Nivel Apagado (o sin shaders): dragón estático en texto.
                Text {
                    anchors.fill: parent
                    visible: root.dragonLevel === "off"
                    text: root.dragonText
                    color: root.cPrimary; opacity: 0.55
                    font.family: "monospace"; fontSizeMode: Text.Fit
                    minimumPixelSize: 6; font.pixelSize: 24
                }
            }
        }
    }
}
