pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../common/CalendarMath.js" as CalendarMath
import "../common/Theme.js" as Theme
import "../services" as Services

PanelWindow { //qmllint disable uncreatable-type
    id: root
    property Services.AppearanceSettings appearance: null
    readonly property var style: root.appearance || Theme
    property bool appearanceInitialized: false
    property int transitionDurationMs: Theme.window.animationDurationMs

    required property var calendarService
    property Services.ReminderService reminderService: null
    property date weekDate: new Date()
    property date monthDate: new Date()
    property date agendaDate: new Date()
    property date now: new Date()
    property string currentView: "week"
    property int weekZoomPercent: Theme.views.weekZoomPercent
    property int monthWeeksPerPage: Theme.views.monthWeeksPerPage
    property int agendaZoomPercent: Theme.views.agendaZoomPercent
    readonly property var loadedView: viewLoader.item
    property date monthVisibleDate: monthDate
    property var selectedEvent: null
    property var editorRequest: null
    property bool surfaceVisible: false
    property bool revealed: false
    property bool managerOpen: false
    property bool conflictOpen: false
    property bool conversionConflictOpen: false
    readonly property bool zipActionsBlocked: root.calendarService.importBusy === true || root.calendarService.subscriptionBusy === true || root.calendarService.caldavBusy === true || root.calendarService.localRemovalBusy === true || root.calendarService.exporter?.busy === true || root.calendarService.zipImporter?.busy === true || !!root.calendarService.caldav?.conversionSession
    readonly property ShellScreen displayScreen: root.screen

    visible: root.surfaceVisible
    anchors.top: true
    implicitWidth: Math.min(root.style.window.maxWidth, Math.round((root.displayScreen ? root.displayScreen.width : root.style.window.maxWidth) * root.style.window.screenWidthPercent / 100))
    implicitHeight: root.style.window.height
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: true
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "quickshell-calendar"
    WlrLayershell.keyboardFocus: root.surfaceVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region {
        item: panel
    }

    HyprlandFocusGrab {
        id: focusGrab
        windows: [root]
        onCleared: zipControls.expanded = false
    }

    Timer {
        id: hideTimer
        interval: root.transitionDurationMs
        repeat: false
        onTriggered: {
            if (!root.revealed)
                root.surfaceVisible = false;
        }
    }

    function applyAppearance(changed) {
        if (root.appearance && !root.appearance.ready)
            return;
        const initial = !root.appearanceInitialized;
        if (initial) {
            root.appearanceInitialized = true;
            root.currentView = root.style.views.defaultView;
        }
        for (const entry of [["week", "weekZoomPercent"], ["month", "monthWeeksPerPage"], ["agenda", "agendaZoomPercent"]]) {
            const view = entry[0], key = entry[1];
            if (!initial && !changed.includes("views." + key))
                continue;
            const value = root.style.views[key];
            if (root.currentView === view && root.loadedView)
                root.loadedView.setZoom(value);
            else
                root[key] = value;
        }
    }

    Connections {
        target: root.appearance
        function onApplied(changed) {
            root.applyAppearance(changed);
        }
    }
    Component.onCompleted: root.applyAppearance([])

    onRevealedChanged: {
        if (root.revealed)
            Qt.callLater(root.reopenZipImport);
        else
            zipControls.expanded = false;
    }

    function reopenZipImport() {
        const dialog = importDialog.item as CalendarZipImportDialog;
        const importer = root.calendarService.zipImporter;
        if (root.revealed && dialog && !dialog.visible && (importer.restoring || importer.phase === "result"))
            dialog.open();
    }

    function screenForFocusedMonitor() {
        for (const candidate of Quickshell.screens) {
            const monitor = Hyprland.monitorFor(candidate);
            if (monitor && monitor.focused)
                return candidate;
        }

        const focusedMonitor = Hyprland.focusedMonitor;
        if (focusedMonitor) {
            for (const candidate of Quickshell.screens) {
                if (candidate.name === focusedMonitor.name)
                    return candidate;
            }
        }

        return root.screen;
    }

    function showWindow() {
        hideTimer.stop();
        root.transitionDurationMs = root.style.window.animationDurationMs;
        const targetScreen = root.screenForFocusedMonitor();
        if (targetScreen)
            root.screen = targetScreen;
        if (!root.surfaceVisible)
            root.surfaceVisible = true;
        root.revealed = true;
    }

    function hideWindow() {
        // Keep animation and hide timer matched if settings change mid-transition.
        root.transitionDurationMs = root.style.window.animationDurationMs;
        root.revealed = false;
        focusGrab.active = false;
        hideTimer.restart();
    }

    function toggleWindow() {
        if (root.revealed)
            root.hideWindow();
        else
            root.showWindow();
        return root.revealed;
    }

    component NavButton: Rectangle {
        id: button

        property bool textOnly: false
        required property string label
        property real buttonWidth: label === "Today" ? 45 : 34
        property bool selected: false
        property bool alert: false
        property alias labelFont: buttonText.font
        signal clicked
        signal rightClicked

        implicitWidth: buttonWidth
        implicitHeight: 30
        radius: root.style.radius
        color: textOnly ? "transparent" : navTap.pressed ? Qt.darker(root.style.surfaceRaised, 1.2) : selected || hover.hovered ? root.style.surfaceRaised : root.style.surface
        border.width: textOnly ? 0 : 1
        border.color: selected ? root.style.accent : root.style.border

        Text {
            id: buttonText
            anchors.centerIn: parent
            text: button.label
            color: navTap.pressed ? Qt.darker(button.alert ? root.style.warning : button.selected ? root.style.accent : root.style.text, 1.2) : button.textOnly ? button.alert ? hover.hovered ? Qt.lighter(root.style.warning, 1.2) : root.style.warning : button.selected ? root.style.accent : hover.hovered ? root.style.text : root.style.textMuted : root.style.text
            font.pixelSize: button.label === "" ? 19 : button.label === "" ? 16 : parent.label === "Today" ? 15 : 13
            font.weight: parent.label === "<" || parent.label === ">" ? Font.Bold : Font.Medium
        }

        HoverHandler {
            id: hover
            enabled: button.enabled
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: navTap
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: (eventPoint, tapButton) => {
                if (tapButton === Qt.RightButton)
                    button.rightClicked();
                else
                    button.clicked();
            }
        }
    }

    component ZipToolbarButton: NavButton {
        labelFont.family: Theme.fontMono
        labelFont.pixelSize: 16
        buttonWidth: 24
        textOnly: true
        opacity: enabled || selected ? 1 : 0.45
        activeFocusOnTab: visible && enabled
        border.width: activeFocus ? 1 : 0
        border.color: root.style.accent
        Accessible.role: Accessible.Button
        Accessible.onPressAction: if (visible && enabled)
            clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    component ReminderWarningText: Text {
        color: root.style.warning
        font.family: root.style.font
        font.pixelSize: 13
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.visible
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    function clearViewSelection() {
        if (root.loadedView)
            root.loadedView.clearSelection();
    }

    function retireCalendar(calendarId) {
        const selected = root.selectedEvent?.calendarId === calendarId;
        const editing = root.editorRequest?.eventData?.calendarId === calendarId || root.editorRequest?.defaults?.calendarId === calendarId;
        if (selected)
            root.selectedEvent = null;
        if (editing)
            root.editorRequest = null;
        if (selected || editing)
            root.clearViewSelection();
    }

    Connections {
        target: root.calendarService
        function onCalendarRemoved(calendarId) {
            root.retireCalendar(calendarId);
        }
        function onCalendarConverted(calendarId) {
            root.retireCalendar(calendarId);
        }
    }

    function navigate(direction) {
        root.clearViewSelection();
        root.closeEventDetails();
        if (root.currentView === "week") {
            root.weekDate = CalendarMath.addDays(root.weekDate, direction * 7);
            return;
        }
        if (root.currentView === "agenda") {
            root.agendaDate = CalendarMath.addDays(root.agendaDate, direction * 14);
            return;
        }
        const target = new Date(root.monthVisibleDate.getTime());
        target.setDate(1);
        target.setMonth(target.getMonth() + direction);
        root.monthDate = target;
        root.monthVisibleDate = target;
    }

    function goToday() {
        root.clearViewSelection();
        root.closeEventDetails();
        const today = new Date();
        if (root.currentView === "week")
            root.weekDate = today;
        else if (root.currentView === "month") {
            root.monthDate = today;
            root.monthVisibleDate = today;
        } else
            root.agendaDate = today;
        if (root.loadedView)
            root.loadedView.resetPosition(today);
    }

    function showWeek() {
        if (root.currentView === "week")
            return;
        root.clearViewSelection();
        root.closeEventDetails();
        root.currentView = "week";
    }

    function showMonth() {
        if (root.currentView === "month")
            return;
        root.clearViewSelection();
        root.closeEventDetails();
        root.monthDate = root.monthVisibleDate;
        root.currentView = "month";
    }

    function showAgenda() {
        if (root.currentView === "agenda")
            return;
        root.clearViewSelection();
        root.closeEventDetails();
        root.currentView = "agenda";
    }

    function showEventDetails(eventData) {
        if (eventData && root.selectedEvent === null && root.editorRequest === null && !detailsCloseTimer.running) {
            const currentEvent = root.calendarService.events.find(event => event.uid === eventData.uid);
            if (root.calendarService.conflictService.isConflicted(currentEvent ?? eventData))
                root.openConflicts();
            else
                root.selectedEvent = JSON.parse(JSON.stringify(currentEvent ?? eventData));
        }
    }

    function openConflicts() {
        detailsCloseTimer.stop();
        root.selectedEvent = null;
        root.editorRequest = null;
        root.managerOpen = false;
        root.conflictOpen = true;
    }

    function closeEventDetails() {
        if (root.selectedEvent !== null || root.editorRequest !== null)
            detailsCloseTimer.restart();
    }

    function headerCreateDefaults() {
        const date = new Date();
        const start = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 9);
        return {
            allDay: false,
            startMs: start.getTime(),
            endMs: start.getTime() + 60 * 60 * 1000
        };
    }

    function openCreate(defaults) {
        detailsCloseTimer.stop();
        root.clearViewSelection();
        root.editorRequest = {
            mode: "create",
            eventData: null,
            defaults
        };
        root.selectedEvent = null;
    }

    function openEdit(eventData) {
        if (!eventData || eventData.readOnly)
            return;
        const master = root.calendarService.events.find(event => event.uid === (eventData.masterUid || eventData.uid));
        if (!master || master.readOnly)
            return;
        root.editorRequest = {
            mode: "edit",
            eventData: master,
            defaults: null
        };
    }

    function cancelEditor() {
        if (root.editorRequest && root.editorRequest.mode === "edit") {
            root.editorRequest = null;
            return;
        }
        root.closeEventDetails();
    }

    function editorSaved(eventData) {
        // Qt var signals marshal nested arrays into list wrappers, not JS arrays.
        root.selectedEvent = JSON.parse(JSON.stringify(eventData));
        root.editorRequest = null;
    }

    function eventDeleted() {
        root.clearViewSelection();
        root.closeEventDetails();
    }

    Timer {
        id: detailsCloseTimer

        interval: 0
        repeat: false
        onTriggered: {
            root.selectedEvent = null;
            root.editorRequest = null;
        }
    }

    Component {
        id: weekViewComponent
        WeekView {
            appearance: root.appearance
            calendarService: root.calendarService
            weekStart: CalendarMath.weekStart(root.weekDate)
            now: root.now
            zoomPercent: root.weekZoomPercent
            onZoomPercentChanged: root.weekZoomPercent = zoomPercent
            onEventActivated: event => root.showEventDetails(event)
            onCreateRequested: defaults => root.openCreate(defaults)
        }
    }

    Component {
        id: monthViewComponent
        MonthView {
            appearance: root.appearance
            calendarService: root.calendarService
            selectedDate: root.monthDate
            now: root.now
            weeksPerPage: root.monthWeeksPerPage
            onWeeksPerPageChanged: root.monthWeeksPerPage = weeksPerPage
            onVisibleDateChanged: {
                root.monthVisibleDate = visibleDate;
            }
            onEventActivated: event => root.showEventDetails(event)
            onCreateRequested: defaults => root.openCreate(defaults)
        }
    }

    Component {
        id: agendaViewComponent
        AgendaView {
            appearance: root.appearance
            calendarService: root.calendarService
            selectedDate: root.agendaDate
            now: root.now
            zoomPercent: root.agendaZoomPercent
            onZoomPercentChanged: root.agendaZoomPercent = zoomPercent
            onEventActivated: event => root.showEventDetails(event)
            onCreateRequested: defaults => root.openCreate(defaults)
        }
    }

    Component {
        id: detailsPanelComponent

        EventDetailsPanel {
            appearance: root.appearance
            eventData: root.selectedEvent
            calendarService: root.calendarService
            onCloseRequested: root.closeEventDetails()
            onEditRequested: event => root.openEdit(event)
            onDeleted: root.eventDeleted()
        }
    }

    Component {
        id: editorPanelComponent

        EventEditorPanel {
            appearance: root.appearance
            calendarService: root.calendarService
            mode: root.editorRequest ? root.editorRequest.mode : "create"
            eventData: root.editorRequest ? root.editorRequest.eventData : null
            defaults: root.editorRequest ? root.editorRequest.defaults : null
            onSaved: event => root.editorSaved(event)
            onCancelRequested: root.cancelEditor()
        }
    }

    Component {
        id: detailsOverlayComponent
        Item {
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.48)

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    preventStealing: true
                    onClicked: root.closeEventDetails()
                    onWheel: wheel => wheel.accepted = true
                }
            }
            Loader {
                id: panelLoader
                z: 1
                x: Math.round((parent.width - width) / 2)
                y: headerBar.height + Math.round((parent.height - headerBar.height - height) / 2)
                width: Math.min(root.editorRequest ? 460 : 430, Math.max(0, parent.width - 48))
                height: Math.min(root.editorRequest ? 800 : 550, Math.max(0, parent.height - headerBar.height - 48))
                sourceComponent: root.editorRequest ? editorPanelComponent : detailsPanelComponent
            }
        }
    }

    ClippingRectangle {
        id: panel

        opacity: root.style.window.opacity
        layer.enabled: true

        width: parent.width
        height: parent.height
        y: root.revealed ? 0 : -height
        color: root.style.background
        border.width: 0
        border.color: "transparent"
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: root.style.window.bottomCornerRadius
        bottomRightRadius: root.style.window.bottomCornerRadius

        Behavior on y {
            NumberAnimation {
                duration: root.transitionDurationMs
                easing.type: Easing.OutCubic
            }
        }

        HoverHandler {
            id: panelHover
            onHoveredChanged: {
                if (!hovered || focusGrab.active)
                    return;
                panel.forceActiveFocus(Qt.MouseFocusReason);
                focusGrab.active = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                id: headerBar
                readonly property int sideInset: 10
                readonly property int rowStep: 39
                // Reserve the expanded toolbar's space so the other controls stay put.
                readonly property bool stackViews: width < headerTools.expandedWidth + headerViews.width + 2 * sideInset + 8
                readonly property bool stackDate: width < headerTools.expandedWidth + headerViews.width + headerDate.implicitWidth + 2 * sideInset + 16
                Layout.fillWidth: true
                Layout.preferredHeight: 55 + rowStep * (Number(stackViews) + Number(stackDate))
                color: root.style.background
                border.width: 0
                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: headerBar.sideInset
                    anchors.rightMargin: headerBar.sideInset
                    height: 55

                    Rectangle {
                        id: headerTools
                        // The toggle and last arrow leave 6 and 7 px of trailing space inside their buttons.
                        readonly property real expandedWidth: implicitWidth + (zipControls.visible ? importZipButton.implicitWidth + exportZipButton.implicitWidth + 2 * zipControls.spacing - 1 : 0)
                        anchors.left: parent.left
                        y: (parent.height - height) / 2
                        color: root.style.surface
                        radius: 20
                        height: topLeft.implicitHeight + 3
                        implicitWidth: topLeft.implicitWidth + 30 + (zipControls.visible ? topLeft.spacing + zipMenuButton.implicitWidth - 6 : 0)
                        width: zipControls.expanded ? expandedWidth : implicitWidth
                        RowLayout {
                            id: topLeft
                            anchors.left: parent.left
                            anchors.leftMargin: 15
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            NavButton {
                                label: ""
                                textOnly: true
                                buttonWidth: 15
                                transform: Translate {
                                    y: -1
                                }
                                enabled: root.editorRequest === null && root.calendarService.calendars.some(calendar => calendar.writable === true)
                                selected: root.editorRequest !== null
                                opacity: root.editorRequest !== null || enabled ? 1 : 0.45
                                onClicked: root.openCreate(root.headerCreateDefaults())
                            }
                            NavButton {
                                label: "Today"
                                textOnly: true
                                onClicked: root.goToday()
                                onRightClicked: {
                                    if (root.loadedView)
                                        root.loadedView.resetZoom();
                                }
                            }
                            NavButton {
                                id: managerButton
                                objectName: "calendarManagerOpen"
                                label: ""
                                textOnly: true
                                buttonWidth: 12
                                activeFocusOnTab: true
                                border.width: activeFocus ? 1 : 0
                                border.color: managerButton.alert ? root.style.warning : root.style.accent
                                selected: root.managerOpen && !root.conflictOpen
                                alert: root.calendarService.conflictService.hasConflict
                                Accessible.role: Accessible.Button
                                Accessible.name: root.calendarService.conflictService.hasConflict ? "Manage calendars (" + root.calendarService.conflictService.conflicts.length + " unresolved conflicts)" : "Manage calendars"
                                Accessible.onPressAction: managerButton.clicked()
                                Keys.onPressed: event => {
                                    if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
                                        return;
                                    managerButton.clicked();
                                    event.accepted = true;
                                }
                                onClicked: {
                                    root.conflictOpen = false;
                                    root.conversionConflictOpen = false;
                                    root.managerOpen = true;
                                }
                            }
                        }

                        Row {
                            id: zipControls
                            property bool expanded: false
                            anchors.left: topLeft.right
                            anchors.leftMargin: topLeft.spacing
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            visible: !!root.calendarService.exporter || !!root.calendarService.zipImporter

                            function collapse() {
                                if (zipMenuButton.enabled && (importZipButton.activeFocus || exportZipButton.activeFocus))
                                    zipMenuButton.forceActiveFocus(Qt.TabFocusReason);
                                zipControls.expanded = false;
                            }

                            function openDialog(dialog) {
                                if (zipControls.expanded && zipMenuButton.enabled && dialog) {
                                    zipControls.collapse();
                                    dialog.open();
                                }
                            }

                            Shortcut {
                                sequence: "Escape"
                                enabled: zipControls.expanded
                                onActivated: zipControls.collapse()
                            }

                            ZipToolbarButton {
                                id: zipMenuButton
                                objectName: "calendarZipMenuOpen"
                                label: "󰯎"
                                enabled: zipControls.visible && root.revealed && !root.zipActionsBlocked && !root.managerOpen && !root.conflictOpen && root.selectedEvent === null && root.editorRequest === null
                                selected: zipControls.expanded
                                Accessible.name: "Export and import calendars"
                                Accessible.expandable: true
                                Accessible.expanded: zipControls.expanded
                                KeyNavigation.right: zipControls.expanded ? importZipButton : null
                                onEnabledChanged: if (!enabled)
                                    zipControls.expanded = false
                                onClicked: {
                                    if (!enabled)
                                        return;
                                    if (zipControls.expanded)
                                        zipControls.collapse();
                                    else
                                        zipControls.expanded = true;
                                }
                            }

                            ZipToolbarButton {
                                id: importZipButton
                                objectName: "calendarZipImportOpen"
                                label: "󰜷"
                                visible: zipControls.expanded
                                enabled: zipMenuButton.enabled && !!importDialog.item
                                Accessible.name: "Import ZIP"
                                KeyNavigation.left: zipMenuButton
                                KeyNavigation.right: exportZipButton
                                onClicked: zipControls.openDialog(importDialog.item as CalendarZipImportDialog)
                            }

                            ZipToolbarButton {
                                id: exportZipButton
                                objectName: "calendarExportOpen"
                                label: "󰜮"
                                visible: zipControls.expanded
                                enabled: zipMenuButton.enabled && !!exportDialog.item
                                Accessible.name: "Export ZIP"
                                KeyNavigation.left: importZipButton
                                onClicked: zipControls.openDialog(exportDialog.item as CalendarExportDialog)
                            }
                        }
                    }

                    Rectangle {
                        id: headerViews
                        anchors.right: parent.right
                        y: (parent.height - height) / 2 + (headerBar.stackViews ? headerBar.rowStep : 0)
                        color: root.style.surface
                        radius: 20
                        height: navRow.implicitHeight + 3
                        width: navRow.implicitWidth + 20
                        RowLayout {
                            id: navRow
                            anchors.centerIn: parent
                            spacing: 3
                            NavButton {
                                label: "週"
                                buttonWidth: 20
                                textOnly: true
                                selected: root.currentView === "week"
                                onClicked: root.showWeek()
                            }
                            NavButton {
                                label: "月"
                                buttonWidth: 20
                                textOnly: true
                                selected: root.currentView === "month"
                                onClicked: root.showMonth()
                            }
                            NavButton {
                                label: "程"
                                buttonWidth: 20
                                textOnly: true
                                selected: root.currentView === "agenda"
                                onClicked: root.showAgenda()
                            }
                        }
                    }
                }

                Rectangle {
                    id: headerDate
                    objectName: "calendarHeaderDate"
                    readonly property real centeredX: (parent.width - width) / 2
                    color: root.style.surface
                    radius: 20
                    implicitWidth: topMiddle.implicitWidth + 10
                    width: Math.min(implicitWidth, Math.max(0, parent.width - 2 * headerBar.sideInset))
                    height: topMiddle.implicitHeight + 3
                    x: headerBar.stackDate ? centeredX : Math.max(headerTools.expandedWidth + headerBar.sideInset + 8, Math.min(centeredX, parent.width - headerViews.width - headerBar.sideInset - 8 - width))
                    y: (55 - height) / 2 + (headerBar.stackDate ? headerBar.rowStep * (headerBar.stackViews ? 2 : 1) : 0)
                    RowLayout {
                        id: topMiddle
                        anchors.fill: parent
                        anchors.leftMargin: 5
                        anchors.rightMargin: 5
                        spacing: 1
                        NavButton {
                            label: "<"
                            textOnly: true
                            onClicked: root.navigate(-1)
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: 142
                            text: Qt.formatDate(root.currentView === "month" ? root.monthVisibleDate : root.currentView === "week" ? root.weekDate : root.agendaDate, "MMMM yyyy")
                            font.family: root.style.font
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            color: root.style.text
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        NavButton {
                            label: ">"
                            textOnly: true
                            onClicked: root.navigate(1)
                        }
                    }
                }
            }

            ReminderWarningText {
                objectName: "calendarReminderUrgencyWarning"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.leftMargin: headerBar.sideInset
                Layout.rightMargin: headerBar.sideInset
                Layout.bottomMargin: 4
                text: root.reminderService?.urgencyWarning ?? ""
                visible: text.length > 0
            }

            Item {
                Layout.fillWidth: true
                Layout.bottomMargin: 4
                implicitHeight: Math.max(notificationWarning.implicitHeight, dismissReminderWarning.height)
                visible: notificationWarning.text.length > 0

                ReminderWarningText {
                    id: notificationWarning
                    objectName: "calendarReminderSendWarning"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    // Reserve equal space on both sides to keep the warning centered.
                    anchors.leftMargin: headerBar.sideInset + dismissReminderWarning.width + 4
                    anchors.rightMargin: anchors.leftMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.reminderService?.notificationError ?? ""
                }

                NavButton {
                    id: dismissReminderWarning
                    objectName: "calendarDismissReminderWarning"
                    anchors.right: parent.right
                    anchors.rightMargin: headerBar.sideInset
                    anchors.verticalCenter: parent.verticalCenter
                    label: "×"
                    labelFont.pixelSize: 16
                    buttonWidth: 24
                    textOnly: true
                    alert: true
                    activeFocusOnTab: visible
                    border.width: activeFocus ? 1 : 0
                    border.color: root.style.accent
                    Accessible.role: Accessible.Button
                    Accessible.name: "Dismiss reminder notification warning"
                    Accessible.onPressAction: clicked()
                    Keys.onSpacePressed: clicked()
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    onClicked: root.reminderService.dismissNotificationError()
                }
            }

            Loader {
                id: viewLoader

                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: root.currentView === "week" ? weekViewComponent : root.currentView === "month" ? monthViewComponent : agendaViewComponent
            }
        }

        Rectangle {
            id: legendCard

            anchors.right: parent.right
            anchors.rightMargin: 15
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 15
            z: 50
            width: legendColumn.implicitWidth + 28
            height: legendColumn.implicitHeight + 23
            radius: root.style.radius
            color: root.style.surface
            border.width: 1
            border.color: root.style.border

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onWheel: wheel => wheel.accepted = true
            }

            ColumnLayout {
                id: legendColumn

                x: 12
                y: 12
                spacing: root.style.layout.legendItemSpacing

                Repeater {
                    model: root.calendarService.calendars

                    delegate: Item {
                        id: calendarEntry

                        required property var modelData

                        Layout.preferredWidth: calendarRow.implicitWidth
                        Layout.preferredHeight: calendarRow.implicitHeight

                        RowLayout {
                            id: calendarRow

                            spacing: root.style.layout.legendDotSpacing

                            Rectangle {
                                Layout.preferredWidth: 8
                                Layout.preferredHeight: 8
                                Layout.alignment: Qt.AlignVCenter
                                radius: 4
                                color: calendarEntry.modelData.visible ? calendarEntry.modelData.color : "transparent"
                                border.width: calendarEntry.modelData.visible ? 0 : 1
                                border.color: calendarEntry.modelData.color
                            }

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: calendarEntry.modelData.name
                                textFormat: Text.PlainText
                                color: rowMouse.pressed ? Qt.darker(root.style.textMuted, 1.2) : root.style.textMuted
                                opacity: calendarEntry.modelData.visible || rowMouse.containsMouse ? 1 : 0.5
                                font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            id: rowMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.calendarService.setCalendarVisible(calendarEntry.modelData.id, !calendarEntry.modelData.visible)
                        }
                    }
                }
            }
        }

        Loader {
            id: detailsLoader
            anchors.fill: parent
            z: 100
            active: root.selectedEvent !== null || root.editorRequest !== null
            sourceComponent: detailsOverlayComponent
        }

        Loader {
            id: managerLoader
            anchors.fill: parent
            z: 200
            active: root.managerOpen && !root.conflictOpen
            sourceComponent: managerPanelComponent
        }

        Loader {
            id: conflictLoader
            anchors.fill: parent
            z: 300
            active: root.conflictOpen
            sourceComponent: conflictPanelComponent
        }

        Rectangle {
            anchors.fill: parent
            z: 400
            color: Qt.rgba(0, 0, 0, 0.48)
            visible: (exportDialog.item as CalendarExportDialog)?.visible === true || (importDialog.item as CalendarZipImportDialog)?.visible === true
        }

        MouseArea {
            id: zipOutsidePress
            anchors.fill: parent
            z: 90
            visible: zipControls.expanded
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => mouse.accepted = !zipControls.contains(zipControls.mapFromItem(zipOutsidePress, mouse.x, mouse.y))
            // Keep the grab through release so the click cannot activate controls underneath.
            onClicked: zipControls.collapse()
        }

        Loader {
            id: exportDialog
            active: !!root.calendarService.exporter
            sourceComponent: CalendarExportDialog {
                parent: panel
                dim: false
                appearance: root.appearance
                exporter: root.calendarService.exporter
            }
        }

        Loader {
            id: importDialog
            active: !!root.calendarService.zipImporter
            sourceComponent: CalendarZipImportDialog {
                parent: panel
                dim: false
                appearance: root.appearance
                importer: root.calendarService.zipImporter
                conflictService: root.calendarService.conflictService
            }
            onLoaded: Qt.callLater(root.reopenZipImport)
        }
    }

    Component {
        id: managerPanelComponent
        CalendarManagerPanel {
            appearance: root.appearance
            calendarService: root.calendarService
            onCloseRequested: root.managerOpen = false
            onConflictResolutionRequested: {
                root.conversionConflictOpen = false;
                root.openConflicts();
            }
            onConversionReviewRequested: {
                root.conversionConflictOpen = true;
                root.conflictOpen = true;
            }
        }
    }

    Component {
        id: conflictPanelComponent
        ConflictResolutionPanel {
            appearance: root.appearance
            conflictService: root.calendarService.conflictService
            conversionService: root.conversionConflictOpen ? root.calendarService.caldav : null
            onCloseRequested: {
                root.conflictOpen = false;
                root.conversionConflictOpen = false;
            }
        }
    }
}
