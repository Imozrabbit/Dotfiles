pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../common/CalendarMath.js" as CalendarMath
import "../common/Theme.js" as Theme

Rectangle {
    id: root
    property QtObject appearance: null
    readonly property var style: root.appearance || Theme

    required property var eventData
    required property var calendarService
    readonly property var details: eventData ? CalendarMath.eventDetails(eventData, calendarService.calendars) : null
    readonly property color eventColor: details ? details.color : root.style.accent
    readonly property bool writable: eventData && eventData.readOnly !== true
    readonly property string repeatSummary: root.repeatLabel()
    readonly property int labelSpacing: 5
    property bool confirmingDelete: false
    property bool deletePending: false
    property bool deleteCommitted: false
    property string actionError: ""

    signal closeRequested
    signal editRequested(var eventData)
    signal deleted(string uid)

    Connections {
        target: root.calendarService
        function onEventMutationFinished(result) {
            if (!root.deletePending)
                return;
            root.deletePending = false;
            if (result.cacheWarning) {
                root.deleteCommitted = true;
                root.actionError = result.message;
                return;
            }
            if (result.ok)
                root.deleted(result.uid);
            else
                root.actionError = result.message;
        }
    }

    color: root.style.surface
    radius: 13
    border.width: 1
    border.color: root.style.border
    clip: true
    focus: true

    Keys.onEscapePressed: event => {
        root.closeRequested();
        event.accepted = true;
    }

    Component.onCompleted: root.forceActiveFocus()

    function sameDay(left, right) {
        return left.getFullYear() === right.getFullYear() && left.getMonth() === right.getMonth() && left.getDate() === right.getDate();
    }

    function repeatLabel() {
        if (root.eventData && root.eventData.readOnly === true && typeof root.eventData.recurrenceSummary === "string")
            return root.eventData.recurrenceSummary;
        const rule = root.eventData && root.eventData.recurrence;
        if (!rule || !Number.isSafeInteger(rule.interval) || rule.interval < 1)
            return "";
        const index = ["daily", "weekly", "monthly", "yearly"].indexOf(rule.frequency);
        if (index < 0)
            return "";
        return rule.interval === 1 ? ["Daily", "Weekly", "Monthly", "Yearly"][index] : "Every " + rule.interval + " " + ["days", "weeks", "months", "years"][index];
    }

    function timeLabel() {
        if (!root.details)
            return "Time unavailable";
        const start = new Date(root.details.startMs);
        const displayEnd = new Date(root.details.displayEndMs);
        if (root.details.allDay) {
            if (root.sameDay(start, displayEnd))
                return Qt.formatDate(start, "dddd, MMMM d, yyyy") + " · All day";
            return Qt.formatDate(start, "MMM d, yyyy") + " – " + Qt.formatDate(displayEnd, "MMM d, yyyy") + " · All day";
        }
        const end = new Date(root.details.endMs);
        if (root.sameDay(start, end)) {
            const startTime = Qt.formatTime(start, "HH:mm");
            const endTime = Qt.formatTime(end, "HH:mm");
            if (startTime === endTime && end.getTime() > start.getTime())
                return Qt.formatDate(start, "dddd, MMMM d, yyyy") + " · " + Qt.formatDateTime(start, "HH:mm t") + "–" + Qt.formatDateTime(end, "HH:mm t");
            return Qt.formatDate(start, "dddd, MMMM d, yyyy") + " · " + startTime + "–" + endTime;
        }
        return Qt.formatDate(start, "MMM d, yyyy") + " " + Qt.formatTime(start, "HH:mm") + " – " + Qt.formatDate(end, "MMM d, yyyy") + " " + Qt.formatTime(end, "HH:mm");
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        preventStealing: true
        onPressed: root.forceActiveFocus()
        onWheel: wheel => wheel.accepted = true
    }

    Rectangle {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 70
        topLeftRadius: root.radius
        topRightRadius: root.radius
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: Qt.rgba(root.eventColor.r, root.eventColor.g, root.eventColor.b, 0.18)

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.right: closeButton.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            transform: Translate {
                y: 2
            }
            text: root.details ? root.details.title : "Untitled"
            textFormat: Text.PlainText
            color: root.style.text
            font.pixelSize: 20
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }

        Rectangle {
            id: closeButton

            anchors.top: parent.top
            anchors.topMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 10
            width: 20
            height: 20
            radius: 16
            color: closeMouse.pressed ? Qt.darker(root.style.surfaceRaised, 1.2) : closeHover.hovered ? root.style.surfaceRaised : root.style.surface
            border.width: 0
            border.color: root.style.border

            Text {
                anchors.centerIn: parent
                text: ""
                color: root.style.text
                font.pixelSize: 18
            }

            HoverHandler {
                id: closeHover
                cursorShape: Qt.PointingHandCursor
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                preventStealing: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.closeRequested()
            }
        }
    }

    Flickable {
        id: detailsFlickable

        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: actionFooter.top
        contentWidth: width
        contentHeight: detailsColumn.height + 50
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        ColumnLayout {
            id: detailsColumn

            x: 20
            y: 20
            width: Math.max(0, detailsFlickable.width - 40)
            spacing: 14

            Text {
                text: "WHEN"
                color: root.style.textMuted
                font.pixelSize: 9
                font.letterSpacing: 1.2
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: root.labelSpacing - detailsColumn.spacing
                text: root.timeLabel()
                color: root.style.text
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }

            ColumnLayout {
                id: repeatSection

                visible: root.repeatSummary.length > 0
                Layout.fillWidth: true
                spacing: root.labelSpacing

                Text {
                    text: "REPEAT"
                    color: root.style.textMuted
                    font.pixelSize: 9
                    font.letterSpacing: 1.2
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    text: root.repeatSummary
                    textFormat: Text.PlainText
                    color: root.style.text
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: -detailsColumn.spacing
                Layout.alignment: Qt.AlignTop
                color: root.style.border
            }

            Text {
                text: "CALENDAR"
                color: root.style.textMuted
                font.pixelSize: 9
                font.letterSpacing: 1.2
                font.weight: Font.DemiBold
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: root.labelSpacing - detailsColumn.spacing
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 10
                    Layout.preferredHeight: 10
                    Layout.alignment: Qt.AlignVCenter
                    radius: 5
                    color: root.eventColor
                }

                Text {
                    Layout.fillWidth: true
                    text: root.details ? root.details.calendarName : "Unknown calendar"
                    textFormat: Text.PlainText
                    color: root.style.text
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: -detailsColumn.spacing
                Layout.alignment: Qt.AlignTop
                color: root.style.border
            }

            Text {
                text: "LOCATION"
                color: root.style.textMuted
                font.pixelSize: 9
                font.letterSpacing: 1.2
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: root.labelSpacing - detailsColumn.spacing
                text: root.details ? root.details.location : "No location"
                textFormat: Text.PlainText
                color: root.style.text
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: -detailsColumn.spacing
                Layout.alignment: Qt.AlignTop
                color: root.style.border
            }

            Text {
                text: "DESCRIPTION"
                color: root.style.textMuted
                font.pixelSize: 9
                font.letterSpacing: 1.2
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: root.labelSpacing - detailsColumn.spacing
                text: root.details ? root.details.description : "No description"
                textFormat: Text.PlainText
                color: root.style.text
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: -detailsColumn.spacing
                Layout.alignment: Qt.AlignTop
                color: root.style.border
            }

            Text {
                text: "REMINDERS"
                color: root.style.textMuted
                font.pixelSize: 9
                font.letterSpacing: 1.2
                font.weight: Font.DemiBold
            }

            Repeater {
                model: root.details ? root.details.reminders : []

                delegate: Text {
                    required property string modelData
                    required property int index

                    Layout.fillWidth: true
                    Layout.leftMargin: 2
                    Layout.topMargin: index === 0 ? root.labelSpacing - detailsColumn.spacing : 0
                    text: "- " + modelData
                    textFormat: Text.PlainText
                    color: root.style.text
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
            }

            Text {
                visible: root.details && root.details.reminders.length === 0
                Layout.fillWidth: true
                Layout.topMargin: root.labelSpacing - detailsColumn.spacing
                text: "No reminders"
                color: root.style.textMuted
                font.pixelSize: 13
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: -detailsColumn.spacing
                Layout.alignment: Qt.AlignTop
                color: root.style.border
            }

            Rectangle {
                implicitWidth: statusText.implicitWidth + 18
                implicitHeight: 28
                radius: 14
                color: root.style.surfaceRaised
                border.width: 1
                border.color: root.style.border

                Text {
                    id: statusText

                    anchors.centerIn: parent
                    text: root.details ? root.details.status : "Read-only"
                    textFormat: Text.PlainText
                    color: root.style.textMuted
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }
        }
    }

    Item {
        id: actionFooter

        visible: root.writable
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: visible ? footerContent.implicitHeight + 24 : 0

        ColumnLayout {
            id: footerContent

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottomMargin: 15
            spacing: 8

            RowLayout {
                visible: !root.confirmingDelete
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 34 : 0
                spacing: 8

                ActionButton {
                    appearance: root.appearance
                    label: root.eventData && root.eventData.recurrence ? "Edit series" : "Edit"
                    primary: true
                    onClicked: root.editRequested(root.eventData)
                }

                Item {
                    Layout.fillWidth: true
                }

                ActionButton {
                    appearance: root.appearance
                    label: root.eventData && root.eventData.recurrence ? "Delete series" : "Delete"
                    destructive: true
                    onClicked: {
                        root.actionError = "";
                        root.confirmingDelete = true;
                    }
                }
            }

            RowLayout {
                visible: root.confirmingDelete
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 34 : 0
                spacing: 8

                ActionButton {
                    appearance: root.appearance
                    label: root.deleteCommitted ? "Deletion saved" : root.eventData && root.eventData.recurrence ? "Delete entire series" : "Delete permanently"
                    destructive: true
                    enabled: !root.deleteCommitted && !root.deletePending
                    onClicked: {
                        const result = root.calendarService.deleteEvent(root.eventData.masterUid || root.eventData.uid, root.eventData.revision);
                        if (result.ok)
                            if (result.pending)
                                root.deletePending = true;
                            else
                                root.deleted(result.uid);
                        else
                            root.actionError = result.message;
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                ActionButton {
                    appearance: root.appearance
                    label: "Cancel"
                    onClicked: {
                        root.confirmingDelete = false;
                        root.actionError = "";
                    }
                }
            }

            Text {
                visible: root.actionError.length > 0
                Layout.fillWidth: true
                text: root.actionError
                textFormat: Text.PlainText
                color: root.style.currentTime
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }
    }
}
