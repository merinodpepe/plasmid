import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "../core"

// Pantalla de bloqueo (ext-session-lock-v1): fondo desenfocado, anillos giratorios, reloj y PIN/contraseña vía PAM.
// TODO-verificar-API: nombres exactos de PamContext (onPamMessage/respond/onCompleted) en la versión de Quickshell instalada.
Scope {
    id: root
    property string pin: ""
    property bool failed: false
    property string wall: ""

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/plasmid/wallpaper"
        onLoaded: root.wall = text().trim()
        Component.onCompleted: reload()
    }
    PamContext {
        id: pam
        config: "password.conf"
        configDirectory: Qt.resolvedUrl("pam").toString().replace("file://", "")
        onPamMessage: if (responseRequired) respond(root.pin)
        onCompleted: result => {
            if (result === PamResult.Success) { Panels.locked = false; root.pin = ""; root.failed = false }
            else { root.failed = true; root.pin = "" }
        }
    }
    function submit() { if (pin.length > 0 && !pam.active) pam.start() }

    WlSessionLock {
        id: lock
        locked: Panels.locked
        WlSessionLockSurface {
            color: "black"
            SystemClock { id: clk; precision: SystemClock.Seconds }
            Image { id: bg; anchors.fill: parent; source: root.wall !== "" ? "file://" + root.wall : ""; fillMode: Image.PreserveAspectCrop; visible: false }
            MultiEffect { anchors.fill: parent; source: bg; blurEnabled: true; blur: 1.0; blurMax: 64; visible: root.wall !== "" }
            Rectangle { anchors.fill: parent; color: "black"; opacity: 0.55 }

            // anillos
            Item {
                id: rings; anchors.centerIn: parent; width: 520; height: 520
                Repeater { model: 4
                    Canvas {
                        required property int index
                        anchors.centerIn: parent; width: 200 + index * 90; height: width
                        rotation: 0
                        RotationAnimator on rotation { from: 0; to: index % 2 ? -360 : 360; duration: 30000 + index * 12000; loops: Animation.Infinite; running: !Theme.still && !Microtrack.freeze }
                        onPaint: {
                            const c = getContext("2d"); c.reset()
                            c.lineWidth = 2; c.strokeStyle = index % 2 ? Theme.tertiary : Theme.primary; c.globalAlpha = 0.65 - index * 0.1
                            c.beginPath(); c.arc(width / 2, height / 2, width / 2 - 2, 0.2, Math.PI * (1.1 + index * 0.15)); c.stroke()
                        }
                    }
                }
                Column {
                    anchors.centerIn: parent; spacing: 6
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.family: Theme.mono; font.pixelSize: 54; font.bold: true
                           text: Qt.formatDateTime(clk.date, "hh:mm") }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.onSurfaceVariant; font.family: Theme.mono; font.pixelSize: 13
                           text: Qt.formatDateTime(clk.date, "dddd, d MMMM") }
                    Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 8; height: 20; topPadding: 14
                        Repeater { model: root.pin.length
                            Rectangle { width: 10; height: 10; radius: 5; color: root.failed ? Theme.error : Theme.primary } } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.error; font.family: Theme.mono; font.pixelSize: 11
                           text: root.failed ? "Contraseña incorrecta" : ""; opacity: root.failed ? 1 : 0 }
                }
            }
            // entrada de teclado (invisible): captura cualquier tecla
            TextInput {
                id: input; width: 1; height: 1; opacity: 0; focus: true; echoMode: TextInput.Password
                text: root.pin
                onTextChanged: { root.pin = text; root.failed = false }
                Keys.onReturnPressed: root.submit()
                Keys.onEnterPressed: root.submit()
                Keys.onEscapePressed: { text = "" }
                Component.onCompleted: forceActiveFocus()
            }
            MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }
        }
    }
}
