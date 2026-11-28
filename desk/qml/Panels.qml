pragma Singleton
import QtQuick
import Quickshell

// Estado de los paneles: solo uno abierto a la vez (current). El bloqueo es independiente.
Singleton {
    property string current: ""
    property bool locked: false
    function toggle(name) { current = (current === name) ? "" : name }
    function close() { current = "" }
}
