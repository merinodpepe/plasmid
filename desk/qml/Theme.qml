pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Paleta de matugen (~/.cache/plasmid/colors.json) + medidas comunes. Se recarga sola al cambiar el fondo.
Singleton {
    id: root
    property color primary: "#a6c8ff"
    property color onPrimary: "#003060"
    property color secondary: "#bcc7dc"
    property color tertiary: "#dabce2"
    property color surface: "#111418"
    property color surfaceContainer: "#1d2024"
    property color surfaceHigh: "#272a2f"
    property color onSurface: "#e1e2e8"
    property color onSurfaceVariant: "#c3c6cf"
    property color outline: "#8d9199"
    property color error: "#ffb4ab"

    readonly property color glass: Qt.rgba(surface.r, surface.g, surface.b, 0.78)
    readonly property color pill: Qt.rgba(surface.r, surface.g, surface.b, 0.72)
    readonly property color line: Qt.rgba(onSurface.r, onSurface.g, onSurface.b, 0.10)
    readonly property color soft: Qt.rgba(onSurface.r, onSurface.g, onSurface.b, 0.07)
    readonly property string mono: "JetBrains Mono"
    readonly property int radius: 22
    readonly property int pillH: 32
    readonly property int anim: 220
    // Reducir movimiento / batería baja: sin animaciones decorativas.
    readonly property bool still: Microtrack.reduceMotion || Microtrack.batteryLow

    function parse(txt) {
        try {
            const c = JSON.parse(txt)
            if (c.primary) primary = c.primary
            if (c.on_primary) onPrimary = c.on_primary
            if (c.secondary) secondary = c.secondary
            if (c.tertiary) tertiary = c.tertiary
            if (c.surface) surface = c.surface
            if (c.surface_container) surfaceContainer = c.surface_container
            if (c.surface_high) surfaceHigh = c.surface_high
            if (c.on_surface) onSurface = c.on_surface
            if (c.on_surface_variant) onSurfaceVariant = c.on_surface_variant
            if (c.outline) outline = c.outline
            if (c.error) error = c.error
        } catch (e) { console.warn("Theme: colors.json inválido") }
    }
    FileView {
        path: Quickshell.env("HOME") + "/.cache/plasmid/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parse(text())
    }
}
