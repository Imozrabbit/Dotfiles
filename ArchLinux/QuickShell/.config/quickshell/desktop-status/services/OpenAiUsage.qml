import QtQuick
import Quickshell
import Quickshell.Io

import "OpenAiUsage.js" as Usage

Scope {
    id: root

    required property var plans
    required property date currentDate
    property bool enabled: true
    readonly property var allowedPlans: Usage.validPlans(root.plans)
    readonly property string selectedPlan: root.allowedPlans.includes(selection.plan) ? selection.plan : root.allowedPlans[0]
    readonly property bool canSwitchPlan: root.allowedPlans.length > 1
    property var snapshot: null
    property bool available: false
    property string error: "No quota reading available"
    property double lastAttemptAt: 0
    property bool initialized: false
    property bool queryPending: false
    property int generation: 0
    property int queryGeneration: -1
    property string queryPlan: ""
    property bool outputFinished: false
    property bool errorFinished: false
    property bool processExited: false
    property bool timedOut: false
    property int exitCode: -1
    readonly property double nextResetAt: {
        if (!root.snapshot)
            return 0;
        const times = [root.snapshot.fiveHour?.resetAt, root.snapshot.weekly?.resetAt].filter(value => typeof value === "number" && value > root.snapshot.fetchedAt);
        return times.length > 0 ? Math.min(...times) : 0;
    }
    readonly property bool resetDue: root.nextResetAt > 0 && root.currentDate.getTime() >= root.nextResetAt

    PersistentProperties {
        id: selection
        reloadableId: "openaiQuotaSelection"
        property string plan: ""

        onLoaded: {
            root.reconcileSelection();
            root.initialized = true;
            Qt.callLater(root.refresh, true);
        }
    }

    onAllowedPlansChanged: {
        if (root.initialized)
            root.reconcileSelection();
    }
    onSelectedPlanChanged: root.invalidateReading()
    onEnabledChanged: root.invalidateReading()
    onResetDueChanged: {
        if (!root.resetDue)
            return;
        if (root.lastAttemptAt < root.nextResetAt)
            root.refreshAfterReset();
        else if (root.queryPending)
            root.available = false;
    }

    function reconcileSelection() {
        if (!root.allowedPlans.includes(selection.plan))
            selection.plan = root.allowedPlans[0];
    }

    function cyclePlan() {
        if (root.canSwitchPlan)
            selection.plan = root.allowedPlans[(root.allowedPlans.indexOf(root.selectedPlan) + 1) % root.allowedPlans.length];
    }

    function invalidateReading() {
        root.generation++;
        root.lastAttemptAt = 0;
        root.available = false;
        root.snapshot = null;
        root.error = "No quota reading available";
        if (root.initialized && root.enabled)
            Qt.callLater(root.refresh, true);
    }

    function refreshAfterReset() {
        root.generation++;
        root.available = false;
        root.error = "Reset due; refreshing quota";
        Qt.callLater(root.refresh, true);
    }

    function refresh(force) {
        const elapsed = Date.now() - root.lastAttemptAt;
        if (!root.initialized || !root.enabled || root.queryPending || queryProcess.running || !force && elapsed >= 0 && elapsed < 300000)
            return;
        root.lastAttemptAt = Date.now();
        root.outputFinished = false;
        root.errorFinished = false;
        root.processExited = false;
        root.timedOut = false;
        root.exitCode = -1;
        root.queryPlan = root.selectedPlan;
        root.queryGeneration = root.generation;
        root.queryPending = true;
        watchdog.restart();
        queryProcess.running = true;
    }

    function finishQuery() {
        if (!root.queryPending || !root.outputFinished || !root.errorFinished || !root.processExited)
            return;
        watchdog.stop();
        root.queryPending = false;
        if (root.queryGeneration !== root.generation) {
            // Let renewal finish before discarding a superseded reading.
            Qt.callLater(root.refresh, true);
            return;
        }
        const resetAt = root.nextResetAt;
        // The process can finish before SystemClock reports the reset.
        if (resetAt > root.lastAttemptAt && resetAt <= Date.now()) {
            root.refreshAfterReset();
            return;
        }
        if (root.timedOut)
            return;
        const data = root.exitCode === 0 ? Usage.parseStatus(queryOutput.text) : null;
        if (!data || data.plan !== root.queryPlan) {
            root.available = false;
            root.error = root.exitCode === 0 ? "Invalid quota response" : queryError.text.trim().slice(0, 200) || "Quota query failed";
            return;
        }
        root.snapshot = data;
        if (root.queryGeneration !== root.generation)
            return;
        root.error = "";
        root.available = true;
    }

    function checkStartFailure() {
        if (!root.queryPending || queryProcess.running || root.processExited)
            return;
        watchdog.stop();
        root.queryPending = false;
        if (root.queryGeneration !== root.generation) {
            Qt.callLater(root.refresh, true);
        } else {
            root.available = false;
            root.error = "Could not start quota collector";
        }
    }

    Process {
        id: queryProcess
        command: ["python3", Quickshell.shellPath("scripts/openai_usage.py"), root.queryPlan]
        onRunningChanged: {
            if (!queryProcess.running && !root.processExited)
                Qt.callLater(root.checkStartFailure);
        }
        stdout: StdioCollector {
            id: queryOutput
            onStreamFinished: {
                root.outputFinished = true;
                root.finishQuery();
            }
        }
        stderr: StdioCollector {
            id: queryError
            onStreamFinished: {
                root.errorFinished = true;
                root.finishQuery();
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: function (exitCode) {
            root.exitCode = exitCode;
            root.processExited = true;
            root.finishQuery();
        }
        // qmllint enable signal-handler-parameters
    }

    Timer {
        id: watchdog
        interval: 45000
        repeat: false
        onTriggered: {
            root.timedOut = true;
            if (root.queryGeneration === root.generation) {
                root.available = false;
                root.error = "Quota request timed out";
            }
            queryProcess.running = false;
        }
    }

    Timer {
        interval: 300000
        running: root.initialized && root.enabled
        repeat: true
        onTriggered: root.refresh(false)
    }
}
