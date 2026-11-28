import QtQuick
import Quickshell
import Quickshell.Io

// Radial de Wi-Fi / Bluetooth: círculo central con la conexión activa y satélites con las redes/dispositivos cercanos.
PopPanel {
    id: p
    name: "net"; pw: 520; ph: 520; place: "right"
    property bool wifi: true
    JsonProc { id: st; command: ["plasmid-net", "status"]; interval: 5000; active: p.shown }
    JsonProc { id: scan; command: ["plasmid-net", "wifi-scan"]; active: p.shown && p.wifi }
    JsonProc { id: bt; command: ["plasmid-net", "bt-list"]; active: p.shown && !p.wifi }
    onShownChanged: if (shown) { st.refresh(); scan.refresh(); bt.refresh() }
    onWifiChanged: { scan.refresh(); bt.refresh() }

    Process { id: act }
    function run(args) { act.command = args; act.running = true; refreshT.restart() }
    Timer { id: refreshT; interval: 2500; onTriggered: { st.refresh(); scan.refresh(); bt.refresh() } }

    readonly property var items: wifi ? (scan.data || []) : (bt.data || [])
    readonly property string centerName: wifi ? (st.data && st.data.ssid ? st.data.ssid : (st.data && st.data.wifi_on ? "Sin conexión" : "Wi-Fi apagado"))
                                              : (bt.data ? (bt.data.filter(d => d.connected)[0] || { name: (st.data && st.data.bt_on ? "Sin dispositivo" : "Bluetooth apagado") }).name : "…")

    Item {
        id: stage
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tabs.top; margins: 20 }
        // anillos decorativos
        Repeater { model: 3
            Rectangle { anchors.centerIn: parent; width: 150 + index * 110; height: width; radius: width / 2
                        color: "transparent"; border.color: Theme.line; opacity: 1 - index * 0.25 } }
        Rectangle {
            id: hub
            anchors.centerIn: parent; width: 120; height: 120; radius: 60; color: Theme.primary
            Column { anchors.centerIn: parent; width: parent.width - 20; spacing: 2
                Text { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 30; text: p.wifi ? "📶" : "🎧" }
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: Theme.onPrimary
                       font.family: Theme.mono; font.pixelSize: 11; font.bold: true; text: p.centerName }
            }
        }
        Repeater {
            model: p.items
            Rectangle {
                required property var modelData
                required property int index
                readonly property real ang: -Math.PI / 2 + index * 2 * Math.PI / Math.max(1, p.items.length)
                readonly property bool on: p.wifi ? modelData.active : modelData.connected
                x: stage.width / 2 + Math.cos(ang) * 150 - width / 2
                y: stage.height / 2 + Math.sin(ang) * 150 - height / 2
                width: 104; height: 40; radius: 14
                color: on ? Theme.surfaceHigh : Theme.soft; border.color: on ? Theme.primary : Theme.line
                Column { anchors.centerIn: parent; width: parent.width - 12
                    Text { width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 10
                           text: p.wifi ? modelData.ssid : modelData.name }
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 9
                           text: p.wifi ? modelData.signal + "%" + (modelData.secure ? " 🔒" : "") : (on ? "conectado" : "emparejado") } }
                MouseArea { anchors.fill: parent; onClicked: {
                    if (p.wifi) p.run(["plasmid-net", "wifi-connect", modelData.ssid])
                    else p.run(["plasmid-net", modelData.connected ? "bt-disconnect" : "bt-connect", modelData.mac]) } }
            }
        }
    }
    Row {
        id: tabs
        anchors { bottom: parent.bottom; bottomMargin: 18; horizontalCenter: parent.horizontalCenter }
        spacing: 10
        Repeater {
            model: [{ n: "Wi-Fi", w: true }, { n: "Bluetooth", w: false }]
            Rectangle {
                width: 120; height: 34; radius: 17; color: p.wifi === modelData.w ? Theme.primary : Theme.soft
                Text { anchors.centerIn: parent; color: p.wifi === modelData.w ? Theme.onPrimary : Theme.onSurface; font.family: Theme.mono; font.pixelSize: 12; text: modelData.n }
                MouseArea { anchors.fill: parent; onClicked: p.wifi = modelData.w }
            }
        }
        Rectangle {
            width: 34; height: 34; radius: 17; color: Theme.soft
            Text { anchors.centerIn: parent; color: Theme.onSurface; text: "⏻" }
            MouseArea { anchors.fill: parent; onClicked: p.run(["plasmid-net", p.wifi ? "wifi-toggle" : "bt-toggle"]) }
        }
    }
}
