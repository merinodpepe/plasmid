import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import "../core"

// Reproductor Spotify (MPRIS): carátula, controles y espectro cava.
Scope {
    id: root
    property var bars: []
    readonly property var player: {
        const ps = Mpris.players.values
        for (let i = 0; i < ps.length; i++)
            if (ps[i].identity && ps[i].identity.toLowerCase().indexOf("spotify") >= 0) return ps[i]
        return null
    }

    Process {
        command: ["plasmid-cava"]
        running: root.player !== null && root.player.isPlaying && !Microtrack.freeze
        stdout: SplitParser { onRead: data => root.bars = data.split(";").map(Number) }
    }

    PanelWindow {
        screen: Quickshell.screens[0]
        visible: root.player !== null
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "plasmid-spotify"
        exclusionMode: ExclusionMode.Ignore
        anchors { left: true; bottom: true }
        margins { left: 24; bottom: 24 }
        implicitWidth: 380; implicitHeight: 130
        color: "transparent"

        Rectangle {
            anchors.fill: parent; radius: 14; color: "#cc111418"
            Row {
                anchors { fill: parent; margins: 10 }
                spacing: 12
                Image {
                    width: 110; height: 110; fillMode: Image.PreserveAspectCrop
                    source: root.player ? root.player.trackArtUrl : ""
                }
                Column {
                    width: parent.width - 122; spacing: 4
                    Text { width: parent.width; elide: Text.ElideRight; color: "white"; font.bold: true
                           text: root.player ? root.player.trackTitle : "" }
                    Text { width: parent.width; elide: Text.ElideRight; color: "#bbbbbb"
                           text: root.player ? root.player.trackArtist : "" }
                    Row {
                        spacing: 16
                        Repeater {
                            model: [{ g: "⏮", a: "prev" }, { g: "⏯", a: "toggle" }, { g: "⏭", a: "next" }]
                            Text {
                                text: modelData.g; color: "white"; font.pixelSize: 22
                                MouseArea { anchors.fill: parent
                                    onClicked: {
                                        if (!root.player) return
                                        if (modelData.a === "prev") root.player.previous()
                                        else if (modelData.a === "next") root.player.next()
                                        else root.player.togglePlaying()
                                    } }
                            }
                        }
                    }
                    Row {
                        height: 36; spacing: 2
                        Repeater {
                            model: root.bars.length > 0 ? root.bars : 24
                            Rectangle {
                                width: 6; anchors.bottom: parent.bottom; radius: 2; color: "#a6c8ff"
                                height: root.bars.length > 0 ? Math.max(2, modelData / 100 * 36) : 2
                            }
                        }
                    }
                }
            }
        }
    }
}
