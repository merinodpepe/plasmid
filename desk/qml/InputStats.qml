import QtQuick
import Quickshell
import "../core"

// Métricas de teclado y ratón (solo contadores): PPM/WPM, totales del día, actividad por horas,
// mapa de calor del ratón (rejilla 48x27) y zonas del teclado. No hay teclas ni texto: ver desk.md.
PopPanel {
    id: p
    name: "input"; pw: 880; ph: 600
    property string range: "today"
    JsonProc { id: st; command: ["plasmid-input", "stats", p.range]; interval: 5000; active: p.shown }
    JsonProc { id: hm; command: ["plasmid-input", "heatmap", "mouse", p.range]; interval: 20000; active: p.shown }
    JsonProc { id: hk; command: ["plasmid-input", "heatmap", "keys", p.range]; interval: 20000; active: p.shown }
    function reload() { st.refresh(); hm.refresh(); hk.refresh() }
    onShownChanged: if (shown) reload()
    onRangeChanged: reload()

    readonly property var s: st.data && st.data.ev === "input_stats" ? st.data : null
    readonly property bool off: s !== null && s.enabled === false
    readonly property string problem: st.data && st.data.ev === "error" ? st.data.msg
        : (s && !s.enabled ? "Métricas desactivadas (METRICS=off en config.env)"
        : (s && s.status !== "on" ? (s.hint ? s.hint : "Sin dispositivos de entrada") : ""))
    function num(n) { return n >= 10000 ? Math.round(n / 1000) + "k" : "" + n }
    readonly property real maxHour: { let m = 1; if (s) for (const h of s.hours) m = Math.max(m, h.keys + h.clicks); return m }

    Column {
        anchors { fill: parent; margins: 22 }
        spacing: 14
        Row {
            spacing: 10
            Repeater {
                model: [{ k: "today", t: "Hoy" }, { k: "week", t: "7 días" }]
                Rectangle {
                    required property var modelData
                    width: 80; height: 28; radius: 14
                    color: p.range === modelData.k ? Theme.primary : Theme.soft
                    Text { anchors.centerIn: parent; font.family: Theme.mono; font.pixelSize: 12
                           color: p.range === modelData.k ? Theme.onPrimary : Theme.onSurface; text: modelData.t }
                    MouseArea { anchors.fill: parent; onClicked: p.range = modelData.k }
                }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 10
                   text: "solo contadores · nunca teclas ni texto" }
        }
        Text { visible: p.problem !== ""; width: parent.width; wrapMode: Text.WordWrap; color: Theme.error
               font.family: Theme.mono; font.pixelSize: 11; text: p.problem }
        Row {
            spacing: 12
            Repeater {
                model: [
                    { k: "PPM actual", v: p.s ? "" + p.s.ppm : "--" },
                    { k: "WPM pico", v: p.s ? "" + p.s.wpm_peak : "--" },
                    { k: "Teclas", v: p.s ? p.num(p.s.keys) : "--" },
                    { k: "Clics", v: p.s ? p.num(p.s.clicks) : "--" },
                    { k: "Scroll", v: p.s ? p.num(p.s.scroll) : "--" }
                ]
                Rectangle {
                    required property var modelData
                    width: 154; height: 62; radius: 14; color: Theme.soft
                    Column { anchors.centerIn: parent
                        Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 10; text: modelData.k }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.primary; font.family: Theme.mono; font.pixelSize: 22; font.bold: true; text: modelData.v } }
                }
            }
        }
        // actividad por horas (teclas + clics del último día del rango)
        Rectangle {
            width: parent.width; height: 90; radius: 14; color: Theme.soft
            Row {
                anchors { fill: parent; margins: 10 }
                spacing: 3
                Repeater {
                    model: 24
                    Item {
                        required property int index
                        width: (parent.width - 23 * 3) / 24; height: parent.height
                        Rectangle { anchors.bottom: lb.top; anchors.bottomMargin: 2; width: parent.width; radius: 3; color: Theme.tertiary
                            height: Math.max(2, (parent.height - 14) * (p.s ? (p.s.hours[index].keys + p.s.hours[index].clicks) / p.maxHour : 0)) }
                        Text { id: lb; anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                               color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 8; text: index % 3 === 0 ? index : "" }
                    }
                }
            }
        }
        Row {
            spacing: 14
            // mapa de calor del ratón (48x27)
            Rectangle {
                width: 480; height: 270 + 20; radius: 14; color: Theme.soft
                Canvas {
                    id: cv
                    anchors { fill: parent; margins: 10 }
                    property var d: hm.data
                    onDChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset()
                        const gx = d && d.gx ? d.gx : 48, gy = d && d.gy ? d.gy : 27
                        const w = width / gx, h = height / gy
                        c.fillStyle = Qt.rgba(Theme.onSurface.r, Theme.onSurface.g, Theme.onSurface.b, 0.05)
                        c.fillRect(0, 0, width, height)
                        if (!d || !d.cells || !d.max) return
                        for (const cell of d.cells) {
                            const a = 0.15 + 0.85 * Math.sqrt(cell[2] / d.max)
                            c.fillStyle = Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, a)
                            c.fillRect(cell[0] * w, cell[1] * h, Math.ceil(w), Math.ceil(h))
                        }
                    }
                    Connections { target: Theme; function onPrimaryChanged() { cv.requestPaint() } }
                }
            }
            // zonas del teclado: 4 filas x 3 tercios + espacio
            Rectangle {
                width: 350; height: 290; radius: 14; color: Theme.soft
                Column {
                    anchors.centerIn: parent; spacing: 6
                    Text { color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 10; text: "zonas del teclado" }
                    Grid {
                        columns: 3; spacing: 6
                        Repeater {
                            model: 12
                            Rectangle {
                                required property int index
                                readonly property real n: hk.data && hk.data.zones ? hk.data.zones[index].n : 0
                                width: 98; height: 40; radius: 8; color: Theme.primary
                                opacity: 0.12 + 0.88 * (hk.data && hk.data.max ? n / hk.data.max : 0)
                            }
                        }
                    }
                    Rectangle {
                        width: 306; height: 26; radius: 8; color: Theme.primary
                        readonly property real n: hk.data && hk.data.zones ? hk.data.zones[12].n : 0
                        opacity: 0.12 + 0.88 * (hk.data && hk.data.max ? n / hk.data.max : 0)
                    }
                }
            }
        }
    }
}
