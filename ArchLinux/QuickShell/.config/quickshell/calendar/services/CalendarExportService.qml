import QtQuick
import Quickshell.Io

QtObject {
    id: root

    required property string helperPath
    property string operation: ""
    readonly property bool busy: root.operation !== ""
    property var selection: null
    property var result: null
    property string pendingUrl: ""

    function reset() {
        if (!root.busy) {
            root.result = null;
            root.selection = null;
        }
    }

    function inspect(url) {
        if (root.busy)
            return;
        root.reset();
        root.pendingUrl = url;
        root.start("inspect", {
            url
        });
    }

    function write(refresh, replace) {
        if (root.busy || !root.selection || replace !== root.selection.exists)
            return;
        root.start("write", {
            url: root.selection.url,
            revision: root.selection.revision,
            refresh,
            replace
        });
        root.selection = null;
    }

    function start(action, request) {
        root.result = null;
        root.operation = action;
        worker.command = [root.helperPath, "export-zip", action];
        worker.running = true;
        worker.write(JSON.stringify(request) + "\n");
    }

    function finished(code) {
        if (!root.busy)
            return;
        let reply;
        try {
            reply = JSON.parse(output.text);
        } catch (error) {
            reply = null;
        }
        const failure = root.operation === "inspect" ? "ZIP helper unavailable. Rebuild or update Calendar." : "Export interrupted. Check the destination; any requested refresh may have run.";
        if (!reply || reply.ok !== (code === 0)) {
            root.result = {
                ok: false,
                message: failure
            };
        } else if (!reply.ok) {
            root.result = typeof reply.message === "string" ? reply : {
                ok: false,
                message: failure
            };
        } else if (root.operation === "inspect") {
            if (typeof reply.destination === "string" && typeof reply.exists === "boolean" && typeof reply.revision === "string" && /^[a-f0-9]{64}$/.test(reply.revision))
                root.selection = Object.assign({
                    url: root.pendingUrl
                }, reply);
            else
                root.result = {
                    ok: false,
                    message: failure
                };
        } else {
            root.result = typeof reply.destination === "string" && Array.isArray(reply.exported) && Array.isArray(reply.skipped) ? reply : {
                ok: false,
                message: failure
            };
        }
        root.operation = "";
        root.pendingUrl = "";
    }

    property Process exportProcess: Process {
        id: worker
        stdinEnabled: true
        stdout: StdioCollector {
            id: output
        }
        onExited: (exitCode, exitStatus) => root.finished(exitCode)
        onRunningChanged: {
            if (!running && root.busy) {
                const action = root.operation;
                Qt.callLater(() => {
                    if (!worker.running && root.operation === action)
                        root.finished(-1);
                });
            }
        }
    }
}
