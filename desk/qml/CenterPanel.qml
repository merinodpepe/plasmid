import QtQuick
import Quickshell
import "../core"

// Panel central: reloj grande, calendario mensual, tiempo con arco horario y medidores circulares.
PopPanel {
    id: p
    name: "center"; pw: 860; ph: 520; place: "top"
    property int monthShift: 0
    readonly property date now: clock.date
    SystemClock { id: clock; precision: SystemClock.Seconds }
    JsonProc { id: stat; command: ["plasmid-sysstat"]; interval: 3000; active: p.shown }
    readonly property date shownMonth: new Date(now.getFullYear(), now.getMonth() + monthShift, 1)

    Row {
        anchors { fill: parent; margins: 24 }
        spacing: 28
        // ── izquierda: reloj + calendario ──
        Column {
            width: 400; spacing: 14
            Text { color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 64; font.bold: true
                   text: Qt.formatDateTime(p.now, "hh:mm") + " "
                   Text { anchors { left: parent.right; bottom: parent.bottom; bottomMargin: 10 } color: Theme.primary
                          font.family: Theme.mono; font.pixelSize: 22; text: Qt.formatDateTime(p.now, "ss") } }
            Text { color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 14
                   text: Qt.formatDateTime(p.now, "dddd, d 'de' MMMM yyyy") }
            Row {
                spacing: 10
                Text { color: Theme.onSurface; font.pixelSize: 18; text: "‹"; MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: p.monthShift-- } }
                Text { width: 190; horizontalAlignment: Text.AlignHCenter; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 14; font.bold: true
                       text: Qt.formatDate(p.shownMonth, "MMMM yyyy").toUpperCase() }
                Text { color: Theme.onSurface; font.pixelSize: 18; text: "›"; MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: p.monthShift++ } }
            }
            Grid {
                columns: 7; spacing: 4
                Repeater { model: ["L", "M", "X", "J", "V", "S", "D"]
                    Text { width: 52; horizontalAlignment: Text.AlignHCenter; color: Theme.outline; font.family: Theme.mono; font.pixelSize: 11; text: modelData } }
                Repeater {
                    model: 42
                    Rectangle {
                        required property int index
                        readonly property int offset: (p.shownMonth.getDay() + 6) % 7
                        readonly property int day: index - offset + 1
                        readonly property int dim: new Date(p.shownMonth.getFullYear(), p.shownMonth.getMonth() + 1, 0).getDate()
                        readonly property bool valid: day >= 1 && day <= dim
                        readonly property bool today: valid && p.monthShift === 0 && day === p.now.getDate()
                        width: 52; height: 30; radius: 10
                        color: today ? Theme.primary : "transparent"
                        Text { anchors.centerIn: parent; visible: parent.valid; text: parent.day; font.family: Theme.mono; font.pixelSize: 12
                               color: parent.today ? Theme.onPrimary : Theme.onSurface }
                    }
                }
            }
        }
        // ── derecha: tiempo + medidores ──
        Column {
            width: 380; spacing: 16
            Row {
                spacing: 14
                Text { font.pixelSize: 44; text: Weather.icon }
                Column {
                    Text { color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 34; font.bold: true
                           text: Weather.ok ? Math.round(Weather.temp) + "°" : "--" }
                    Text { color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 12; text: Weather.desc }
                }
            }
            // Arco de temperaturas de las próximas 24 h.
            Canvas {
                id: arc
                width: 380; height: 130
                property var hours: Weather.hourly
                onHoursChanged: requestPaint()
                Connections { target: Theme; function onPrimaryChanged() { arc.requestPaint() } }
                onPaint: {
                    const c = getContext("2d"); c.reset()
                    const hs = hours; if (!hs || hs.length < 2) return
                    let lo = 1e9, hi = -1e9
                    for (const h of hs) { lo = Math.min(lo, h.t); hi = Math.max(hi, h.t) }
                    const cx = width / 2, cy = height - 8, R = 150
                    c.strokeStyle = Qt.rgba(1, 1, 1, 0.10); c.lineWidth = 1
                    c.beginPath(); c.arc(cx, cy + 80, R, Math.PI * 1.18, Math.PI * 1.82); c.stroke()
                    c.strokeStyle = Theme.primary; c.lineWidth = 3; c.lineCap = "round"
                    c.beginPath()
                    const pts = []
                    for (let i = 0; i < hs.length; i++) {
                        const a = Math.PI * 1.18 + (Math.PI * 0.64) * i / (hs.length - 1)
                        const r = R - 6 + 18 * (hs[i].t - lo) / Math.max(1, hi - lo)
                        pts.push([cx + Math.cos(a) * r, cy + 80 + Math.sin(a) * r])
                        if (i === 0) c.moveTo(pts[i][0], pts[i][1]); else c.lineTo(pts[i][0], pts[i][1])
                    }
                    c.stroke()
                    c.fillStyle = Theme.onSurface
                    c.beginPath(); c.arc(pts[0][0], pts[0][1], 5, 0, Math.PI * 2); c.fill()
                    c.fillStyle = Theme.onSurfaceVariant; c.font = "10px monospace"
                    for (let i = 0; i < hs.length; i += 4) {
                        c.fillText(hs[i].h + "h", pts[i][0] - 8, pts[i][1] + 16)
                        c.fillText(Math.round(hs[i].t) + "°", pts[i][0] - 7, pts[i][1] - 8)
                    }
                }
            }
            Row {
                spacing: 18
                Gauge { value: stat.data ? stat.data.cpu : 0; label: "CPU" }
                Gauge { value: stat.data ? stat.data.ram : 0; label: "RAM"; tint: Theme.secondary }
                Gauge { value: stat.data ? stat.data.disk : 0; label: "DISCO"; tint: Theme.tertiary }
                Gauge { value: stat.data ? stat.data.temp : 0; label: "TEMP"; unit: "°"; tint: Theme.error }
            }
        }
    }
}
