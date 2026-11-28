import QtQuick

// Píldora de la barra: fondo de cristal, contenido en fila. `hot` la rellena con el color primario.
Rectangle {
    id: p
    property bool hot: false
    property int pad: 12
    property int spacing: 8
    signal clicked()
    default property alias content: row.data
    height: Theme.pillH
    width: row.implicitWidth + pad * 2
    radius: height / 2
    color: hot ? Theme.primary : (ma.containsMouse ? Qt.lighter(Theme.pill, 1.3) : Theme.pill)
    border.color: Theme.line
    Behavior on color { ColorAnimation { duration: 140 } }
    Behavior on width { NumberAnimation { duration: Theme.still ? 0 : 180; easing.type: Easing.OutCubic } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: p.spacing
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: p.clicked() }
}
