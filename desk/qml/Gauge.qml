import QtQuick

// Anillo de progreso (0..100) con etiqueta central.
Item {
    id: g
    property real value: 0
    property string label: ""
    property string unit: "%"
    property color tint: Theme.primary
    property int stroke: 7
    implicitWidth: 76; implicitHeight: 76
    Behavior on value { NumberAnimation { duration: Theme.still ? 0 : 500; easing.type: Easing.OutCubic } }
    onValueChanged: cv.requestPaint()
    onTintChanged: cv.requestPaint()
    Canvas {
        id: cv
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d"); c.reset()
            const r = Math.min(width, height) / 2 - g.stroke
            const cx = width / 2, cy = height / 2
            c.lineWidth = g.stroke; c.lineCap = "round"
            c.strokeStyle = Qt.rgba(Theme.onSurface.r, Theme.onSurface.g, Theme.onSurface.b, 0.12)
            c.beginPath(); c.arc(cx, cy, r, 0, Math.PI * 2); c.stroke()
            c.strokeStyle = g.tint
            c.beginPath(); c.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0.001, Math.min(1, g.value / 100))); c.stroke()
        }
    }
    Column {
        anchors.centerIn: parent
        Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 15; font.bold: true
               text: Math.round(g.value) + g.unit }
        Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 9
               text: g.label }
    }
}
