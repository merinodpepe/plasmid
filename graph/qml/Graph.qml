// Graph.qml: grafo de conectividad leído de $XDG_RUNTIME_DIR/plasmid/graph.json (lo escribe plasmid-graph.service).
// Layout de fuerzas simple: repulsión entre todos los nodos y muelles en las aristas.
// Se recalcula al cambiar el fichero y al cambiar el tamaño. TODO-verificar: FileView con watchChanges tras un mv atómico.
import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property color fondo: "#1e1e2e"
    property color texto: "#dcdcdc"
    readonly property string ficheroJson: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/plasmid/graph.json"
    property var nodos: []     // [{id, kind, label, x, y}]
    property var aristas: []   // [{a, b, kind}] con índices en nodos
    property string estado: "esperando graph.json"
    readonly property var colores: ({
        host: "#f5c2e7", interface: "#89b4fa", gateway: "#f9e2af", dns: "#a6e3a1",
        wifi: "#cba6f7", ethernet: "#94e2d5", bluetooth: "#74c7ec",
        process: "#fab387", remote: "#bac2de"
    })

    color: fondo
    radius: 8

    function colorDe(kind) { return colores[kind] || "#cdd6f4" }

    function interpreta(contenido) {
        var datos
        try { datos = JSON.parse(contenido) } catch (e) { estado = "graph.json no válido"; return }
        var lista = datos.nodes || []
        var previas = {}
        var i
        for (i = 0; i < nodos.length; i++) previas[nodos[i].id] = nodos[i]
        var indice = {}
        var nuevos = []
        for (i = 0; i < lista.length; i++) {
            var n = lista[i]
            if (indice[n.id] !== undefined) continue
            var p = previas[n.id]
            var ang = 2 * Math.PI * i / Math.max(1, lista.length)
            indice[n.id] = nuevos.length
            nuevos.push({ id: n.id, kind: n.kind, label: n.label,
                          x: p ? p.x : width / 2 + Math.cos(ang) * width * 0.3,
                          y: p ? p.y : height / 2 + Math.sin(ang) * height * 0.3 })
        }
        var enlaces = datos.edges || []
        var nuevas = []
        for (i = 0; i < enlaces.length; i++) {
            var e = enlaces[i]
            if (indice[e.from] !== undefined && indice[e.to] !== undefined)
                nuevas.push({ a: indice[e.from], b: indice[e.to], kind: e.kind })
        }
        nodos = nuevos
        aristas = nuevas
        estado = ""
        distribuye()
    }

    function distribuye() {
        var n = nodos.length
        if (n === 0) { lienzo.requestPaint(); return }
        var W = Math.max(width, 100), H = Math.max(height, 100)
        var px = [], py = [], vx = [], vy = []
        var i, j, k, dx, dy, d, f, a, b
        for (i = 0; i < n; i++) {
            px.push(isFinite(nodos[i].x) ? nodos[i].x : W / 2)
            py.push(isFinite(nodos[i].y) ? nodos[i].y : H / 2)
            vx.push(0); vy.push(0)
        }
        var pasos = 200
        for (var it = 0; it < pasos; it++) {
            var fx = new Array(n).fill(0), fy = new Array(n).fill(0)
            for (i = 0; i < n; i++) {
                for (j = i + 1; j < n; j++) {
                    dx = px[i] - px[j]; dy = py[i] - py[j]
                    d = Math.max(Math.sqrt(dx * dx + dy * dy), 1)
                    f = 1500 / (d * d)
                    fx[i] += dx / d * f; fy[i] += dy / d * f
                    fx[j] -= dx / d * f; fy[j] -= dy / d * f
                }
            }
            for (k = 0; k < aristas.length; k++) {
                a = aristas[k].a; b = aristas[k].b
                dx = px[b] - px[a]; dy = py[b] - py[a]
                d = Math.max(Math.sqrt(dx * dx + dy * dy), 1)
                f = (d - 110) * 0.05
                fx[a] += dx / d * f; fy[a] += dy / d * f
                fx[b] -= dx / d * f; fy[b] -= dy / d * f
            }
            for (i = 0; i < n; i++) {
                fx[i] += (W / 2 - px[i]) * 0.02
                fy[i] += (H / 2 - py[i]) * 0.02
                vx[i] = Math.max(-15, Math.min(15, (vx[i] + fx[i]) * 0.5))
                vy[i] = Math.max(-15, Math.min(15, (vy[i] + fy[i]) * 0.5))
                px[i] = Math.max(20, Math.min(W - 20, px[i] + vx[i]))
                py[i] = Math.max(20, Math.min(H - 20, py[i] + vy[i]))
            }
        }
        for (i = 0; i < n; i++) { nodos[i].x = px[i]; nodos[i].y = py[i] }
        lienzo.requestPaint()
    }

    Canvas {
        id: lienzo
        anchors.fill: parent
        onWidthChanged: root.distribuye()
        onHeightChanged: root.distribuye()
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = "#585b70"
            ctx.lineWidth = 1
            for (var k = 0; k < root.aristas.length; k++) {
                var e = root.aristas[k]
                var A = root.nodos[e.a], B = root.nodos[e.b]
                ctx.beginPath()
                ctx.moveTo(A.x, A.y)
                ctx.lineTo(B.x, B.y)
                ctx.stroke()
            }
            ctx.font = "11px sans-serif"
            ctx.textBaseline = "middle"
            for (var i = 0; i < root.nodos.length; i++) {
                var n = root.nodos[i]
                ctx.beginPath()
                ctx.fillStyle = root.colorDe(n.kind)
                ctx.arc(n.x, n.y, 6, 0, 2 * Math.PI)
                ctx.fill()
                ctx.fillStyle = root.texto
                ctx.fillText(n.label, n.x + 9, n.y)
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.nodos.length === 0
        text: root.estado
        color: root.texto
    }

    Text {
        anchors { left: parent.left; top: parent.top; leftMargin: 10; topMargin: 8 }
        text: "conectividad · " + root.nodos.length + " nodos, " + root.aristas.length + " aristas"
        color: root.texto
        font.pixelSize: 11
        opacity: 0.7
    }

    FileView {
        path: root.ficheroJson
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.interpreta(text())
        onLoadFailed: root.estado = "sin graph.json: ¿activo plasmid-graph.service?"
    }
}
