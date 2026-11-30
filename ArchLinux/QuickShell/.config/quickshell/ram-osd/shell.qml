pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import QtQuick

ShellRoot {
    id: root
    property string targetScreenName: "HDMI-A-1"

    Variants {
        model: Quickshell.screens.filter(screen => screen.name === root.targetScreenName)

        PanelWindow { // qmllint disable uncreatable-type
            required property var modelData
            screen: modelData
            WlrLayershell.namespace: "ram-osd"

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            aboveWindows: false
            focusable: false
            color: "transparent"
            surfaceFormat.opaque: false

            anchors {
                top: true
                left: true
            }
            margins { // qmllint disable unqualified unresolved-type
                top: 20
            }

            DottedBar {
                id: bar
                dots: 47
                value: Mem.used01
                w: 3
                h: 6
                r: 3
                gap: 2
                on: "#f2efe1ff"
                off: "#1ac9c4b8"
            }

            implicitWidth: bar.implicitWidth
            implicitHeight: bar.implicitHeight
        }
    }
}
