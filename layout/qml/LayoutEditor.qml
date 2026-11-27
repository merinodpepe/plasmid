import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Editor visual de layouts. Cada caja es una ventana (x, y, ancho, alto en px lógicos).
// Arrastrar mueve; la esquina redimensiona; un toque alterna flotante/teselada.
// Solo habla con plasmid-layout (Process). Nada se escribe hasta pulsar Guardar.
PanelWindow {
    id: editor

    property bool shown: false
    signal closeRequested()

    readonly property real screenW: Quickshell.screens.length > 0 ? Quickshell.screens[0].width : 1920
    readonly property real screenH: Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080
    property string current: ""
    property var layoutNames: []
    property string statusText: ""
    property string lastOut: ""
    property var pending: null

    visible: shown
    color: "#cc0b0d10"
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "plasmid-layout"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore

    onShownChanged: {
        if (shown) {
            refreshList()
            frame.forceActiveFocus()
        }
    }

    ListModel { id: wins }

    Process {
        id: cli
        stdout: SplitParser { onRead: data => editor.lastOut += data + "\n" }
        onExited: (code, status) => {
            const cb = editor.pending
            const out = editor.lastOut
            editor.pending = null
            editor.lastOut = ""
            if (cb) cb(code, out)
        }
    }

    // Ejecuta plasmid-layout con args; done(codigo, salida) al terminar. stderr va a la salida.
    function run(args, done) {
        if (cli.running) { statusText = "espera: hay una operación en curso"; return }
        pending = done
        lastOut = ""
        cli.command = ["sh", "-c", "plasmid-layout \"$@\" 2>&1", "plasmid-layout"].concat(args)
        cli.running = true
    }

    function refreshList() {
        run(["list"], (code, out) => {
            layoutNames = code === 0 ? out.trim().split("\n").filter(s => s.length > 0) : []
            if (current === "" && layoutNames.length > 0) load(layoutNames[0])
        })
    }

    function load(name) {
        run(["show", name], (code, out) => {
            if (code !== 0) { statusText = out.trim(); return }
            let doc
            try { doc = JSON.parse(out) } catch (e) { statusText = "JSON inválido: " + name; return }
            current = name
            nameField.text = name
            wins.clear()
            for (const w of doc.windows)
                wins.append({ cls: w["class"], wsid: w.workspace, wx: w.at[0], wy: w.at[1],
                              ww: w.size[0], wh: w.size[1], floating: w.floating })
            statusText = "cargado " + name + " (" + doc.windows.length + " ventanas)"
        })
    }

    function toDoc() {
        const ws = []
        for (let i = 0; i < wins.count; i++) {
            const w = wins.get(i)
            ws.push({ "class": w.cls, workspace: w.wsid, at: [w.wx, w.wy],
                      size: [w.ww, w.wh], floating: w.floating })
        }
        return { windows: ws }
    }

    function nameNow() { return nameField.text.trim() }

    function save() {
        const name = nameNow()
        if (name === "") { statusText = "pon un nombre"; return }
        run(["put", name, JSON.stringify(toDoc())], (code, out) => {
            statusText = code === 0 ? "guardado " + name : out.trim()
            if (code === 0) { current = name; Qt.callLater(refreshList) }
        })
    }

    // Captura las ventanas vivas del workspace activo en el layout con ese nombre.
    function capture() {
        const name = nameNow()
        if (name === "") { statusText = "pon un nombre"; return }
        run(["save", name], (code, out) => {
            if (code !== 0) { statusText = out.trim(); return }
            Qt.callLater(() => load(name))
        })
    }

    // Aplica el layout guardado en disco (no los cambios sin guardar).
    function apply() {
        const name = nameNow()
        if (name === "") { statusText = "pon un nombre"; return }
        run(["apply", name], (code, out) => {
            statusText = code === 0 ? "aplicado " + name : out.trim()
        })
    }

    function exportLua() {
        const name = nameNow()
        if (name === "") { statusText = "pon un nombre"; return }
        run(["export", name], (code, out) => {
            statusText = code === 0 ? out.trim() : out.trim()
        })
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        color: "transparent"
        focus: editor.shown
        Keys.onEscapePressed: editor.closeRequested()

        Column {
            id: bar
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16 }
            spacing: 10

            Row {
                spacing: 8
                Repeater {
                    model: [
                        { l: "Capturar", act: () => editor.capture() },
                        { l: "Guardar", act: () => editor.save() },
                        { l: "Aplicar", act: () => editor.apply() },
                        { l: "Exportar Lua", act: () => editor.exportLua() },
                        { l: "Recargar", act: () => editor.refreshList() },
                        { l: "Cerrar", act: () => editor.closeRequested() }
                    ]
                    Rectangle {
                        required property var modelData
                        width: lbl.implicitWidth + 24; height: 30; radius: 8
                        color: hover.containsMouse ? "#2a3142" : "#1b2030"
                        Text { id: lbl; anchors.centerIn: parent; text: modelData.l; color: "white"; font.pixelSize: 13 }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: modelData.act()
                        }
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 12
                Repeater {
                    model: editor.layoutNames
                    Text {
                        required property string modelData
                        text: modelData
                        color: modelData === editor.current ? "#a6c8ff" : "#8a93a8"
                        font.pixelSize: 13
                        font.bold: modelData === editor.current
                        MouseArea { anchors.fill: parent; onClicked: editor.load(modelData) }
                    }
                }
            }

            Row {
                spacing: 8
                Rectangle {
                    width: 220; height: 30; radius: 8; color: "#1b2030"
                    TextInput {
                        id: nameField
                        anchors.fill: parent; anchors.margins: 8
                        color: "white"; font.pixelSize: 13
                        onAccepted: editor.save()
                    }
                }
            }

            Text {
                text: editor.statusText + "   ·   arrastrar: mover · esquina: tamaño · toque: flotante/teselada · Esc: cerrar"
                color: "#bbbbbb"; font.pixelSize: 12
            }
        }

        Rectangle {
            id: board
            readonly property real k: width / editor.screenW
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: bar.bottom
            anchors.topMargin: 16
            width: Math.min(frame.width - 32, (frame.height - bar.height - 48) * editor.screenW / editor.screenH)
            height: width * editor.screenH / editor.screenW
            color: "#161a22"; border.color: "#3a4256"; radius: 6

            Repeater {
                model: wins
                Rectangle {
                    id: box
                    required property int index
                    required property string cls
                    required property int wx
                    required property int wy
                    required property int ww
                    required property int wh
                    required property bool floating

                    x: wx * board.k
                    y: wy * board.k
                    width: Math.max(24, ww * board.k)
                    height: Math.max(24, wh * board.k)
                    radius: 4
                    clip: true
                    color: floating ? "#3d5f94" : "#2e3b52"
                    opacity: 0.9
                    border.color: "#a6c8ff"; border.width: 1

                    // Vuelca la geometría de la caja al modelo (coordenadas en px de pantalla).
                    function commit() {
                        wins.setProperty(index, "wx", Math.round(x / board.k))
                        wins.setProperty(index, "wy", Math.round(y / board.k))
                        wins.setProperty(index, "ww", Math.round(width / board.k))
                        wins.setProperty(index, "wh", Math.round(height / board.k))
                    }

                    Text {
                        x: 4; y: 3
                        width: box.width - 8
                        text: box.cls + (box.floating ? "" : " [teselada]")
                        color: "white"; font.pixelSize: 11; elide: Text.ElideRight
                    }

                    DragHandler {
                        target: null
                        property real sx: 0
                        property real sy: 0
                        onActiveChanged: {
                            if (active) { sx = box.x; sy = box.y }
                            else box.commit()
                        }
                        onActiveTranslationChanged: {
                            box.x = Math.max(0, Math.min(board.width - box.width, sx + activeTranslation.x))
                            box.y = Math.max(0, Math.min(board.height - box.height, sy + activeTranslation.y))
                        }
                    }

                    TapHandler {
                        onTapped: wins.setProperty(box.index, "floating", !box.floating)
                    }

                    Rectangle {
                        id: grip
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        width: 12; height: 12
                        color: "#a6c8ff"

                        DragHandler {
                            target: null
                            property real sw: 0
                            property real sh: 0
                            onActiveChanged: {
                                if (active) { sw = box.width; sh = box.height }
                                else box.commit()
                            }
                            onActiveTranslationChanged: {
                                box.width = Math.max(24, Math.min(board.width - box.x, sw + activeTranslation.x))
                                box.height = Math.max(24, Math.min(board.height - box.y, sh + activeTranslation.y))
                            }
                        }
                    }
                }
            }
        }
    }
}
