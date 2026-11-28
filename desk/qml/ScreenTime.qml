import QtQuick
import Quickshell
import "../core"

// Tiempo de pantalla: barras de 7 días, mapa de calor de 4 semanas, ranking de apps y uso por hora.
PopPanel {
    id: p
    name: "screentime"; pw: 880; ph: 560
    property int dayShift: 0
    readonly property string dayStr: {
        const d = new Date(); d.setDate(d.getDate() + dayShift)
        return Qt.formatDate(d, "yyyy-MM-dd")
    }
    function fmt(s) {
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60)
        return h > 0 ? h + "h " + (m < 10 ? "0" : "") + m + "m" : m + "m"
    }
    JsonProc { id: day; command: ["plasmid-screentime", "day", p.dayStr]; interval: 15000; active: p.shown }
    JsonProc { id: week; command: ["plasmid-screentime", "week"]; interval: 60000; active: p.shown }
    onShownChanged: if (shown) { day.refresh(); week.refresh() }
    onDayStrChanged: day.refresh()

    // totales por día (últimos 28) indexados por fecha
    readonly property var byDay: {
        const m = {}
        if (week.data && week.data.days) for (const d of week.data.days) m[d.day] = d.secs
        return m
    }
    function dateOffset(n) { const d = new Date(); d.setDate(d.getDate() + n); return Qt.formatDate(d, "yyyy-MM-dd") }
    readonly property real maxDay: { let mx = 1; for (const k in byDay) mx = Math.max(mx, byDay[k]); return mx }
    readonly property real avg: { let s = 0, n = 0; for (let i = -6; i <= 0; i++) { s += byDay[dateOffset(i)] || 0; n++ } return s / n }

    Column {
        anchors { fill: parent; margins: 22 }
        spacing: 14
        Row {
            spacing: 12
            Text { color: Theme.onSurface; font.pixelSize: 18; text: "‹"; MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: p.dayShift-- } }
            Text { width: 200; horizontalAlignment: Text.AlignHCenter; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 14; font.bold: true
                   text: p.dayShift === 0 ? "Hoy" : p.dayStr }
            Text { color: Theme.onSurface; font.pixelSize: 18; opacity: p.dayShift < 0 ? 1 : 0.3; text: "›"
                   MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: if (p.dayShift < 0) p.dayShift++ } }
        }
        Row {
            spacing: 12
            Repeater {
                model: [{ k: "Media diaria (7 d)", v: p.fmt(p.avg) }, { k: "Total del día", v: p.fmt(day.data ? day.data.total : 0) }]
                Rectangle {
                    width: 200; height: 62; radius: 14; color: Theme.soft
                    Column { anchors.centerIn: parent
                        Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 10; text: modelData.k }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.primary; font.family: Theme.mono; font.pixelSize: 22; font.bold: true; text: modelData.v } }
                }
            }
        }
        Row {
            spacing: 16
            // barras de 7 días
            Rectangle {
                width: 400; height: 120; radius: 14; color: Theme.soft
                Row {
                    anchors { fill: parent; margins: 12 }
                    spacing: 10
                    Repeater {
                        model: 7
                        Item {
                            required property int index
                            readonly property string ds: p.dateOffset(index - 6)
                            width: 41; height: parent.height
                            Rectangle { anchors { bottom: lbl.top; bottomMargin: 4; horizontalCenter: parent.horizontalCenter }
                                width: 26; radius: 6
                                height: Math.max(3, (parent.height - 22) * (p.byDay[parent.ds] || 0) / p.maxDay)
                                color: parent.ds === p.dayStr ? Theme.primary : Theme.outline
                                Behavior on height { NumberAnimation { duration: Theme.still ? 0 : 400; easing.type: Easing.OutCubic } } }
                            Text { id: lbl; anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                                   color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 9
                                   text: ["D", "L", "M", "X", "J", "V", "S"][new Date(parent.ds + "T12:00:00").getDay()] }
                        }
                    }
                }
            }
            // mapa de calor 4 semanas (columnas = semanas, filas = L..D)
            Rectangle {
                width: 400; height: 120; radius: 14; color: Theme.soft
                Grid {
                    anchors.centerIn: parent
                    rows: 7; flow: Grid.TopToBottom; spacing: 4
                    Repeater {
                        model: 28
                        Rectangle {
                            required property int index
                            readonly property string ds: p.dateOffset(index - 27)
                            width: 22; height: 12; radius: 3
                            color: Theme.primary
                            opacity: 0.12 + 0.88 * Math.min(1, (p.byDay[ds] || 0) / p.maxDay)
                        }
                    }
                }
            }
        }
        // uso por hora
        Row {
            height: 60; spacing: 3
            Repeater {
                model: 24
                Item {
                    required property int index
                    width: 32; height: parent.height
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width - 4; radius: 3; color: Theme.tertiary
                        height: Math.max(2, (parent.height) * ((day.data ? day.data.hours[index] : 0) / 3600)) }
                }
            }
        }
        // ranking de apps
        Column {
            width: parent.width; spacing: 8
            Repeater {
                model: day.data ? day.data.apps.slice(0, 5) : []
                Item {
                    required property var modelData
                    width: parent.width; height: 26
                    Text { id: nm; width: 150; elide: Text.ElideRight; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 12; text: modelData.app }
                    Rectangle { x: 160; anchors.verticalCenter: parent.verticalCenter; height: 6; radius: 3; color: Theme.primary
                        width: (parent.width - 260) * modelData.secs / Math.max(1, day.data.apps[0].secs) }
                    Text { anchors.right: parent.right; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 12; text: p.fmt(modelData.secs) }
                }
            }
        }
    }
}
