import QtQuick

// Ecualizador suelto (clic en el volumen de la barra).
PopPanel {
    id: ep
    name: "eq"; pw: 460; ph: 270; place: "right"
    Text { x: 24; y: 18; color: Theme.onSurface; font.family: Theme.mono; font.pixelSize: 14; font.bold: true; text: "Ecualizador" }
    Equalizer { x: 24; y: 52; width: parent.width - 48; active: ep.shown }
}
