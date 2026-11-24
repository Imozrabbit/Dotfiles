pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import qs.core as Core
import "../services/QuotaUsage.js" as Usage

Rectangle {
    id: root

    required property Core.Theme theme
    required property var providers
    required property var services
    required property var displays
    required property date currentDate
    signal refreshRequested(bool force)
    property bool tooltipVisible: false

    implicitWidth: content.implicitWidth + 16
    implicitHeight: content.implicitHeight + 4
    radius: root.theme.radiusMedium
    color: root.theme.quotaBg

    function providerLabel(id) {
        return id === "go" ? "Go" : "OpenAI";
    }

    function providerEntries() {
        const entries = [];
        for (const id of root.providers) {
            const service = root.services?.[id] ?? null;
            entries.push({
                id: id,
                label: root.providerLabel(id),
                snapshot: service?.snapshot ?? null,
                available: service?.available ?? false,
                error: service?.error ?? "No quota reading available",
                display: root.displays?.[id] ?? [],
                separator: false
            });
        }
        for (let index = 0; index < entries.length; index++)
            entries[index].separator = index < entries.length - 1;
        return entries;
    }

    function providerText(entry) {
        return Usage.displayText(entry.display, entry.snapshot, entry.available);
    }

    function windowText(window) {
        const left = Usage.remaining(window);
        if (left === null)
            return "Unavailable";
        return Math.round(left) + "% remaining · resets in " + Usage.countdown(window.resetAt, root.currentDate.getTime());
    }

    function providerRows(entry, prefix) {
        const rows = [];
        if (entry.available && entry.snapshot) {
            rows.push({
                label: prefix + "5-hour",
                value: root.windowText(entry.snapshot.fiveHour)
            });
            rows.push({
                label: prefix + "Weekly",
                value: root.windowText(entry.snapshot.weekly)
            });
            if (entry.snapshot.monthly)
                rows.push({
                    label: prefix + "Monthly",
                    value: root.windowText(entry.snapshot.monthly)
                });
            rows.push({
                label: prefix + "Plan",
                value: entry.snapshot.plan
            });
            rows.push({
                label: prefix + "Status",
                value: entry.snapshot.limitReached ? "Limit reached" : entry.snapshot.allowed ? "Usage allowed" : "Usage not allowed"
            });
        } else {
            rows.push({
                label: prefix + "Status",
                value: entry.error
            });
        }
        if (entry.id === "openai") {
            const available = entry.available && entry.snapshot;
            const credits = available ? entry.snapshot.creditBalance : null;
            const banked = available ? entry.snapshot.bankedResets : null;
            rows.push({
                label: prefix + "Credits",
                value: String(credits ?? "Unavailable")
            });
            rows.push({
                label: prefix + "Banked resets",
                dotCount: banked,
                value: Usage.bankedResetsText(banked)
            });
        }
        rows.push({
            label: prefix + "Updated",
            value: entry.snapshot ? Qt.formatDateTime(new Date(entry.snapshot.fetchedAt), "hh:mm:ss") : "Never"
        });
        return rows;
    }

    function tooltipRows() {
        const entries = root.providerEntries();
        if (!entries.length)
            return [
                {
                    label: "Status",
                    value: "No quota providers configured"
                }
            ];
        const prefix = entries.length > 1;
        const rows = [];
        for (const entry of entries)
            rows.push(...root.providerRows(entry, prefix ? entry.label + " " : ""));
        return rows;
    }

    function headingText() {
        const entries = root.providerEntries();
        return entries.length === 1 ? (entries[0].id === "go" ? "OpenCode Go Usage" : "OpenAI Codex Usage") : "Quota";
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
            model: root.providerEntries()
            delegate: RowLayout {
                required property var modelData
                spacing: 0

                Text {
                    text: root.providerText(parent.modelData)
                    color: parent.modelData.available ? root.theme.quotaColor : root.theme.whiteMutedColor
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.systemUsageFontSize
                    font.bold: true
                }

                Rectangle {
                    visible: parent.modelData.separator
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: root.theme.systemUsageFontSize
                    Layout.alignment: Qt.AlignVCenter
                    color: root.theme.volumeSliderTrackColor
                    opacity: 0.55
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
        heading: root.headingText()
        rows: root.tooltipVisible ? root.tooltipRows() : []
        theme: root.theme
    }
}
