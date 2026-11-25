import QtQuick
import Quickshell
import Quickshell.Io

import "QuotaUsage.js" as Usage

Scope {
    id: root

    required property string provider
    required property date currentDate
    property string plan: "plus"
    readonly property string scriptFile: root.provider === "go" ? "scripts/opencode_go_usage.py" : "scripts/openai_usage.py"
    property var snapshot: null
    property bool available: false
    property string error: "No quota reading available"
    property double lastAttemptAt: 0
    property bool queryPending: false
    property string queryPlan: ""
    property bool outputFinished: false
    property bool errorFinished: false
    property int exitCode: -1
    readonly property double nextResetAt: {
        if (!root.snapshot)
            return 0;
        const times = [root.snapshot.fiveHour?.resetAt, root.snapshot.weekly?.resetAt, root.snapshot.monthly?.resetAt].filter(value => typeof value === "number" && value > root.snapshot.fetchedAt);
        return times.length > 0 ? Math.min(...times) : 0;
    }
    readonly property bool resetDue: root.nextResetAt > 0 && root.currentDate.getTime() >= root.nextResetAt

    onResetDueChanged: {
        if (root.resetDue)
            Qt.callLater(root.refreshAfterReset);
    }

    onPlanChanged: {
        root.snapshot = null;
        root.available = false;
        root.error = "Refreshing quota";
        Qt.callLater(root.refreshSelectedPlan);
    }

    function refreshSelectedPlan() {
        if (root.queryPlan !== root.plan)
            root.refresh(true);
    }

    function refreshAfterReset() {
        if (!root.resetDue)
            return;
        root.available = false;
        root.error = "Reset due; refreshing quota";
        root.refresh(true);
    }

    function refresh(force) {
        const elapsed = Date.now() - root.lastAttemptAt;
        if (root.queryPending || queryProcess.running || !force && elapsed >= 0 && elapsed < 300000)
            return;
        root.lastAttemptAt = Date.now();
        root.outputFinished = false;
        root.errorFinished = false;
        root.exitCode = -1;
        root.queryPlan = root.plan;
        root.queryPending = true;
        watchdog.restart();
        queryProcess.running = true;
    }

    function finishQuery() {
        if (!root.queryPending || !root.outputFinished || !root.errorFinished || root.exitCode < 0)
            return;
        watchdog.stop();
        root.queryPending = false;
        if (root.queryPlan !== root.plan) {
            Qt.callLater(root.refreshSelectedPlan);
            return;
        }
        const data = root.exitCode === 0 ? Usage.parseStatus(queryOutput.text) : null;
        if (!data || data.provider !== root.provider) {
            root.available = false;
            root.error = root.exitCode === 0 ? "Invalid quota response" : queryError.text.trim().slice(0, 200) || "Quota query failed";
            return;
        }
        root.snapshot = data;
        root.error = "";
        root.available = true;
    }

    Process {
        id: queryProcess
        command: ["python3", Quickshell.shellPath(root.scriptFile)].concat(root.provider === "openai" ? [root.queryPlan] : [])
        onRunningChanged: {
            if (!queryProcess.running && !root.queryPending)
                Qt.callLater(root.refreshSelectedPlan);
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
            root.finishQuery();
        }
        // qmllint enable signal-handler-parameters
    }

    Timer {
        id: watchdog
        interval: root.provider === "openai" ? 45000 : 15000
        repeat: false
        onTriggered: {
            root.queryPending = false;
            if (root.queryPlan === root.plan) {
                root.available = false;
                root.error = "Quota request timed out";
            }
            queryProcess.running = false;
        }
    }

    Timer {
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh(false)
    }
}
