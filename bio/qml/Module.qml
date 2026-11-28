import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    PanelWindow {
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "plasmid-bio"
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; right: true }
        margins { top: 48; right: 24 }
        implicitWidth: 280; implicitHeight: 280
        color: "transparent"
        Column {
            spacing: 8
            BioEnv {}
            Slurm {}
            Docker {}
        }
    }
}
