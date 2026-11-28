pragma Singleton
import QtQuick
import Quickshell

// Tiempo (Open-Meteo vía plasmid-weather, caché de 15 min).
Singleton {
    id: root
    readonly property var d: feed.data
    readonly property bool ok: d !== null && d.error === undefined
    readonly property real temp: ok ? d.temp : 0
    readonly property var hourly: ok ? d.hourly : []
    readonly property string icon: ok ? iconFor(d.code) : "·"
    readonly property string desc: ok ? descFor(d.code) : "sin datos"
    function iconFor(c) {
        if (c === 0) return "☀️"
        if (c <= 2) return "⛅"
        if (c === 3) return "☁️"
        if (c === 45 || c === 48) return "🌫️"
        if (c >= 51 && c <= 67) return "🌧️"
        if (c >= 71 && c <= 77) return "❄️"
        if (c >= 80 && c <= 82) return "🌦️"
        if (c >= 95) return "⛈️"
        return "☁️"
    }
    function descFor(c) {
        if (c === 0) return "Despejado"
        if (c <= 2) return "Poco nuboso"
        if (c === 3) return "Nublado"
        if (c === 45 || c === 48) return "Niebla"
        if (c >= 51 && c <= 67) return "Lluvia"
        if (c >= 71 && c <= 77) return "Nieve"
        if (c >= 80 && c <= 82) return "Chubascos"
        if (c >= 95) return "Tormenta"
        return "Nublado"
    }
    property JsonProc feed: JsonProc { command: ["plasmid-weather"]; interval: 900000 }
}
