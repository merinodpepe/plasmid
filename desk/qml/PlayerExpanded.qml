import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// Reproductor expandido: carátula grande con brillo del color dominante, letras sincronizadas (LRCLIB) con resaltado por palabra,
// ecualizador y tarjeta "Recientes" de cristal.
PopPanel {
    id: p
    name: "player"; pw: 1020; ph: 600
    property color dom: Theme.primary
    property var lines: []
    property bool synced: false
    property string plain: ""
    readonly property real pos: Media.player ? Media.player.position : 0
    readonly property int cur: {
        let c = -1
        for (let i = 0; i < lines.length; i++) { if (lines[i].t <= pos + 0.15) c = i; else break }
        return c
    }
    function fmt(s) { const m = Math.floor(s / 60), x = Math.floor(s % 60); return m + ":" + (x < 10 ? "0" : "") + x }

    // color dominante de la carátula
    Process {
        id: domProc
        command: ["plasmid-cover-color", Media.art]
        running: p.shown && Media.art !== ""
        stdout: StdioCollector { onStreamFinished: if (/^#[0-9a-f]{6}$/.test(text.trim())) p.dom = text.trim() }
    }
    // letras
    Process {
        id: lyr
        command: ["plasmid-lyrics", Media.artist, Media.title, String(Media.player ? Media.player.length : 0)]
        running: p.shown && Media.title !== ""
        stdout: StdioCollector { onStreamFinished: {
            try { const o = JSON.parse(text); p.synced = o.synced; p.lines = o.synced ? o.lines : []; p.plain = o.plain || "" }
            catch (e) { p.lines = []; p.plain = "" } } }
    }

    // fondo: carátula desenfocada + velo (glow)
    Image { id: bgImg; anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop; visible: false }
    MultiEffect { anchors.fill: parent; source: bgImg; blurEnabled: true; blur: 1.0; blurMax: 64; opacity: 0.45; visible: Media.art !== "" }
    Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Vertical
        GradientStop { position: 0; color: Qt.rgba(p.dom.r, p.dom.g, p.dom.b, 0.18) }
        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) } } }

    // izquierda: carátula + controles + EQ
    Column {
        x: 28; y: 28; width: 400; spacing: 14
        Item {
            width: 300; height: 300; anchors.horizontalCenter: parent.horizontalCenter
            Rectangle { anchors.centerIn: parent; width: 330; height: 330; radius: 40; color: p.dom; opacity: 0.30
                        layer.enabled: true; layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 48 } }
            Image { id: art; anchors.fill: parent; source: Media.art; fillMode: Image.PreserveAspectCrop; visible: false }
            MultiEffect { anchors.fill: parent; source: art; maskEnabled: true; maskSource: mask }
            Rectangle { id: mask; anchors.fill: parent; radius: 28; visible: false; layer.enabled: true }
        }
        Text { width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; color: "white"; font.pixelSize: 20; font.bold: true; text: Media.title }
        Text { width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; color: Theme.onSurfaceVariant; font.pixelSize: 13; text: Media.artist }
        Item { width: parent.width; height: 16
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Theme.line
                Rectangle { height: 4; radius: 2; color: p.dom; width: parent.width * (Media.player && Media.player.length > 0 ? Math.min(1, p.pos / Media.player.length) : 0) } }
            MouseArea { anchors.fill: parent; onClicked: mouse => { if (Media.player && Media.player.canSeek) Media.player.position = Media.player.length * mouse.x / width } } }
        Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 28
            Text { color: "white"; font.pixelSize: 26; text: "⏮"; MouseArea { anchors.fill: parent; onClicked: Media.player && Media.player.previous() } }
            Text { color: p.dom; font.pixelSize: 34; text: Media.playing ? "⏸" : "▶"; MouseArea { anchors.fill: parent; onClicked: Media.player && Media.player.togglePlaying() } }
            Text { color: "white"; font.pixelSize: 26; text: "⏭"; MouseArea { anchors.fill: parent; onClicked: Media.player && Media.player.next() } } }
        Equalizer { width: parent.width; active: p.shown }
    }

    // derecha: letras + recientes
    Item {
        x: 460; y: 28; width: parent.width - 488; height: parent.height - 56
        ListView {
            id: ll
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 360; clip: true; interactive: false
            model: p.synced ? p.lines : []
            currentIndex: Math.max(0, p.cur)
            highlightRangeMode: ListView.StrictlyEnterRange
            preferredHighlightBegin: 140; preferredHighlightEnd: 200
            highlightMoveDuration: Theme.still ? 0 : 350
            delegate: Item {
                required property var modelData
                required property int index
                width: ll.width; height: words.implicitHeight + 14
                readonly property bool isCur: index === p.cur
                readonly property real prog: isCur && index + 1 < p.lines.length
                    ? Math.max(0, Math.min(1, (p.pos - modelData.t) / Math.max(0.1, p.lines[index + 1].t - modelData.t))) : (isCur ? 1 : 0)
                Flow {
                    id: words; width: parent.width; spacing: 8
                    opacity: isCur ? 1 : 0.35
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Repeater {
                        model: modelData.text.split(" ")
                        Text {
                            required property string modelData
                            required property int index
                            // resaltado por palabra: LRCLIB da tiempos por línea; se reparte por longitud de palabra
                            readonly property var ws: parent.parent.parent.modelData.text.split(" ")
                            readonly property real start: ws.slice(0, index).join(" ").length / Math.max(1, ws.join(" ").length)
                            font.pixelSize: isCur ? 28 : 22; font.bold: true
                            color: isCur && start <= prog ? "white" : Theme.onSurfaceVariant
                            text: modelData
                        }
                    }
                }
            }
        }
        Text { visible: !p.synced; anchors { left: parent.left; right: parent.right; top: parent.top }
               height: 360; wrapMode: Text.WordWrap; elide: Text.ElideRight; color: Theme.onSurfaceVariant; font.pixelSize: 16
               text: p.plain !== "" ? p.plain : "Sin letras para esta canción" }
        // tarjeta de cristal: recientes (MPRIS no expone la cola; ver DECISIONS)
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 140; radius: 20; color: Qt.rgba(1, 1, 1, 0.07); border.color: Qt.rgba(1, 1, 1, 0.14)
            Text { x: 16; y: 10; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 10; text: "RECIENTES" }
            Row { x: 16; y: 34; spacing: 12
                Repeater {
                    model: Media.history.slice(0, 5)
                    Column { width: 84; spacing: 4
                        Image { width: 84; height: 84; source: modelData.art; fillMode: Image.PreserveAspectCrop }
                        Text { width: 84; elide: Text.ElideRight; color: Theme.onSurface; font.pixelSize: 10; text: modelData.title } }
                }
            }
        }
    }
}
