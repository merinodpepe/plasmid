import QtQuick
import Quickshell

// Instancia Plasmid (junto a Caelestia): carga el Module.qml de cada plásmido instalado.
ShellRoot {
    property var modules: ["desk", "bio", "visual", "sec", "graph", "layout"]
    Repeater {
        model: modules
        Loader {
            // Si el plásmido no está instalado, el Loader falla en silencio (solo aviso en el log).
            source: "../" + modelData + "/Module.qml"
        }
    }
}
