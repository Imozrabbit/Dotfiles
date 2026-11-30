pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "services" as Services
import "ui" as Ui

ShellRoot {
    id: root

    property Config config: Config {}
    readonly property ShellScreen targetScreen: Quickshell.screens.find(screen => screen.name === root.config.targetScreenName) ?? null
    readonly property real clockRight: root.config.clockLeft + Math.max(largeClockMetrics.advanceWidth("88"), secondClockMetrics.advanceWidth("88"))
    readonly property real clockBottom: root.config.clockTop + largeClockMetrics.height * 2 + secondClockMetrics.height + root.config.clockLineSpacing * 2
    readonly property real availableWidth: (root.targetScreen?.width ?? 0) - root.config.rightMargin - root.clockRight - root.config.clockGap
    readonly property real availableHeight: Math.min(root.clockBottom, root.targetScreen?.height ?? 0) - root.config.topMargin
    readonly property bool panelFits: root.targetScreen !== null && root.availableWidth > 0 && root.availableHeight > 0
    readonly property bool micEnabled: root.panelFits && root.config.micBatteryEnabled
    readonly property Services.DjiMicBattery micService: micLoader.item as Services.DjiMicBattery

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    FontMetrics {
        id: largeClockMetrics
        font.family: root.config.clockFontFamily
        font.pixelSize: root.config.clockHourMinuteSize
    }
    FontMetrics {
        id: secondClockMetrics
        font.family: root.config.clockFontFamily
        font.pixelSize: root.config.clockSecondSize
    }

    Services.OpenAiUsage {
        id: openAiQuota
        enabled: root.panelFits && root.config.quotaEnabled
        plans: root.config.quotaPlans
        currentDate: clock.date
    }
    LazyLoader {
        id: mouseLoader
        active: root.panelFits && root.config.mouseBatteryEnabled
        Services.MouseBattery {}
    }
    LazyLoader {
        id: micLoader
        active: root.micEnabled || (root.micService?.queryPending ?? false)
        Services.DjiMicBattery {
            enabled: root.micEnabled
        }
    }

    Variants {
        model: root.targetScreen ? [root.targetScreen] : []

        PanelWindow { // qmllint disable uncreatable-type
            required property var modelData
            screen: modelData

            WlrLayershell.namespace: "desktop-status"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            focusable: false
            color: "transparent"
            surfaceFormat.opaque: false

            anchors {
                top: true
                right: true
            }
            margins { // qmllint disable unqualified unresolved-type
                top: root.config.topMargin
                right: root.config.rightMargin
            }

            visible: root.panelFits && (root.config.quotaEnabled || root.config.mouseBatteryEnabled || root.config.micBatteryEnabled)
            implicitWidth: Math.max(1, Math.min(root.config.columnWidth, root.availableWidth))
            implicitHeight: Math.max(1, Math.min(panel.implicitHeight, root.availableHeight))

            Ui.StatusPanel {
                id: panel
                anchors.fill: parent
                config: root.config
                quotaService: openAiQuota
                mouseService: mouseLoader.item
                micService: root.micService
                currentDate: clock.date
            }
        }
    }
}
