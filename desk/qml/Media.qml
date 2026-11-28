pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Reproductor activo (Spotify si existe, si no el primero que suene) + historial de la sesión.
Singleton {
    id: root
    property var history: []
    readonly property var player: {
        const ps = Mpris.players.values
        let first = null
        for (let i = 0; i < ps.length; i++) {
            if (ps[i].identity && ps[i].identity.toLowerCase().indexOf("spotify") >= 0) return ps[i]
            if (!first) first = ps[i]
        }
        return first
    }
    readonly property string title: player ? player.trackTitle : ""
    readonly property string artist: player ? player.trackArtist : ""
    readonly property string art: player ? player.trackArtUrl : ""
    readonly property bool playing: player ? player.isPlaying : false

    onTitleChanged: {
        if (title === "") return
        const h = history.filter(t => t.title !== title)
        h.unshift({ title: title, artist: artist, art: art })
        history = h.slice(0, 8)
    }
    // MPRIS no emite la posición sola: se refresca mientras suena.
    property Timer tick: Timer {
        interval: 250; repeat: true; running: root.playing
        onTriggered: if (root.player) root.player.positionChanged()
    }
}
