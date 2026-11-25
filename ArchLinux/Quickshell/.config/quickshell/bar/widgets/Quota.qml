pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import qs.core as Core
import "../services/QuotaUsage.js" as Usage

Rectangle {
    id: root

    required property Core.Theme theme
    required property var quota
    required property var services
    required property date currentDate
    signal refreshRequested(bool force)
    signal openAiPlanSwitchRequested
    property bool tooltipVisible: false
    readonly property string openAiPlanLabel: (root.services.openai?.plan ?? root.quota.openai?.plan?.[0]) === "business" ? "ChatGPT Business" : "ChatGPT Plus"

    implicitWidth: content.implicitWidth + 16
    implicitHeight: content.implicitHeight + 4
    radius: root.theme.radiusMedium
    color: root.theme.quotaBg

    function windowText(window) {
        const left = Usage.remaining(window);
        if (left === null)
            return "Unavailable";
        return Math.round(left) + "% remaining · resets in " + Usage.countdown(window.resetAt, root.currentDate.getTime());
    }

    function providerRows(id, prefix) {
        const service = root.services[id];
        const snapshot = service?.snapshot;
        const current = service?.available ? snapshot : null;
        const rows = [];
        if (current) {
            rows.push({
                label: prefix + "5-hour",
                value: root.windowText(current.fiveHour)
            }, {
                label: prefix + "Weekly",
                value: root.windowText(current.weekly)
            });
            if (current.monthly)
                rows.push({
                    label: prefix + "Monthly",
                    value: root.windowText(current.monthly)
                });
        }
        if (id === "openai" || current)
            rows.push({
                label: prefix + "Plan",
                value: id === "openai" ? root.openAiPlanLabel : current.plan
            });
        rows.push({
            label: prefix + "Status",
            value: current ? (current.limitReached ? "Limit reached" : current.allowed ? "Usage allowed" : "Usage not allowed") : service?.error ?? "No quota reading available"
        });
        if (id === "openai")
            rows.push({
                label: prefix + "Credits",
                value: String(current?.creditBalance ?? "Unavailable")
            }, {
                label: prefix + "Banked resets",
                dotCount: current?.bankedResets ?? null,
                value: "Unavailable"
            });
        rows.push({
            label: prefix + "Updated",
            value: snapshot ? Qt.formatDateTime(new Date(snapshot.fetchedAt), "hh:mm:ss") : "Never"
        });
        return rows;
    }

    function tooltipRows() {
        const providers = root.quota.providers;
        const rows = [];
        for (const id of providers)
            rows.push(...root.providerRows(id, providers.length > 1 ? (id === "go" ? "Go " : "OpenAI ") : ""));
        return rows;
    }

    onVisibleChanged: {
        if (!visible) {
            tooltipDelay.stop();
            root.tooltipVisible = false;
        }
    }

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: 0

        Repeater {
            model: root.quota.providers
            delegate: RowLayout {
                id: chip
                required property string modelData
                required property int index
                readonly property var service: root.services[chip.modelData]
                spacing: 0

                Text {
                    text: Usage.displayText(root.quota[chip.modelData].display, chip.service?.snapshot, chip.service?.available)
                    color: chip.service?.available ? root.theme.quotaColor : root.theme.whiteMutedColor
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.systemUsageFontSize
                    font.bold: true
                }

                Rectangle {
                    visible: chip.index + 1 < root.quota.providers.length
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: root.theme.systemUsageFontSize
                    Layout.alignment: Qt.AlignVCenter
                    color: root.theme.volumeSliderTrackColor
                    opacity: 0.55
                }

                TapHandler {
                    enabled: chip.modelData === "openai" && root.quota.openai?.plan?.length > 1
                    acceptedButtons: Qt.RightButton
                    onTapped: root.openAiPlanSwitchRequested()
                }
            }
        }
    }

    HoverHandler {
        id: usageHover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: {
            if (hovered) {
                root.refreshRequested(false);
                tooltipDelay.restart();
            } else {
                tooltipDelay.stop();
                root.tooltipVisible = false;
            }
        }
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: root.refreshRequested(true)
    }

    Timer {
        id: tooltipDelay
        interval: 300
        repeat: false
        onTriggered: root.tooltipVisible = usageHover.hovered && root.visible
    }

    SystemStatTooltip {
        visible: root.tooltipVisible
        anchorItem: root
        heading: root.quota.providers.length === 1 ? (root.quota.providers[0] === "go" ? "OpenCode Go Usage" : root.openAiPlanLabel + " · Codex Usage") : "Quota"
        rows: root.tooltipVisible ? root.tooltipRows() : []
        theme: root.theme
    }
}
