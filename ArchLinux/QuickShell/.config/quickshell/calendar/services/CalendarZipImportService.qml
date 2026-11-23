import QtQuick
import Quickshell.Io

QtObject {
    id: root

    required property string helperPath
    required property var registry
    required property bool blocked
    property string phase: "idle"
    property string operation: ""
    readonly property bool busy: root.operation !== ""
    readonly property bool restoring: root.operation === "restore"
    property string sourceUrl: ""
    property string message: ""
    property var preview: null
    property var decisions: ({})
    property var results: []
    property var terminal: null
    property bool badReply: false
    signal finished

    property var conversionSession: null
    readonly property string conversionKind: "zip-restore"
    readonly property bool allowLocalOnly: false
    readonly property bool conversionCanCancel: root.phase === "review"
    readonly property bool conversionReady: root.conversionSession === null
    property int conversionIndex: 0
    property var conversionChoices: []
    property string conversionError: ""
    readonly property var conversionConflict: root.conversionSession?.conflicts?.[root.conversionIndex] ?? null

    function reset() {
        if (root.busy)
            return;
        root.phase = "idle";
        root.preview = null;
        root.decisions = {};
        root.results = [];
        root.message = "";
    }

    function inspect(url) {
        if (root.busy)
            return;
        root.reset();
        if (root.blocked) {
            root.message = "Another calendar change is running or settings are not ready.";
            return;
        }
        root.sourceUrl = url;
        root.phase = "inspecting";
        root.start("inspect", {
            url
        });
    }

    function setDecision(id, value) {
        if (root.phase === "preview")
            root.decisions = Object.assign({}, root.decisions, {
                [id]: Object.assign({
                    id
                }, value)
            });
    }

    readonly property bool readyToRestore: {
        if (root.phase !== "preview" || !root.preview || root.blocked)
            return false;
        const ids = new Set(root.preview.entries.filter(row => row.disposition === "restore").map(row => row.id));
        let eligible = ids.size > 0;
        for (const row of root.preview.entries) {
            const choice = root.decisions[row.id];
            if (row.disposition === "id-conflict") {
                if (choice?.action === "skip")
                    continue;
                if (choice?.action !== "rename" || !/^[a-z0-9][a-z0-9_-]{0,127}$/.test(choice.newId) || choice.newId === row.id || ids.has(choice.newId) || root.registry.profiles.some(profile => profile.id === choice.newId))
                    return false;
                ids.add(choice.newId);
                eligible = true;
            } else if (row.currentColor && choice?.choice === "imported") {
                eligible = true;
            }
        }
        return eligible;
    }

    function restore() {
        if (!root.readyToRestore)
            return;
        root.phase = "restoring";
        root.registry.importOwner = root;
        root.start("restore", {
            url: root.sourceUrl,
            revision: root.preview.revision,
            decisions: Object.values(root.decisions)
        });
    }

    function stageConversionChoice(uid, revision, choice) {
        const conflict = root.conversionConflict;
        if (root.phase !== "review" || !conflict || conflict.uid !== uid || conflict.revision !== revision || !["local", "remote"].includes(choice) || (choice === "local" && conflict.backupAllowed === false))
            return {
                ok: false,
                message: "That event choice is no longer available."
            };
        root.conversionChoices = root.conversionChoices.filter(item => item.uid !== uid).concat([
            {
                uid,
                revision,
                choice
            }
        ]);
        if (root.conversionChoices.length === root.conversionSession.conflicts.length)
            root.resume({
                choices: root.conversionChoices
            });
        else
            root.conversionIndex = root.conversionSession.conflicts.findIndex(c => !root.conversionChoices.some(item => item.uid === c.uid));
        return {
            ok: true
        };
    }

    function cancelConversion() {
        if (root.phase !== "review")
            return {
                ok: false,
                message: "No calendar is waiting for a choice."
            };
        root.resume({
            skip: true
        });
        return {
            ok: true
        };
    }

    function resume(selection) {
        const token = root.conversionSession.token;
        root.phase = "restoring";
        root.conversionSession = null;
        worker.write(JSON.stringify(Object.assign({
            type: "choice",
            token
        }, selection)) + "\n");
    }

    function start(action, request) {
        root.terminal = null;
        root.badReply = false;
        root.message = "";
        root.operation = action;
        worker.command = [root.helperPath, "import-zip", action];
        worker.running = true;
        worker.write(JSON.stringify(request) + "\n");
    }

    function receive(text) {
        if (!root.busy || root.badReply)
            return;
        let frame;
        try {
            if (text.length > 16 * 1024 * 1024)
                throw new Error("ZIP reply too large");
            frame = JSON.parse(text);
        } catch (error) {
            frame = null;
        }
        if (frame && !root.terminal) {
            if (root.operation === "inspect" && typeof frame.ok === "boolean" && (!frame.ok || (typeof frame.source === "string" && /^[a-f0-9]{64}$/.test(frame.revision) && Array.isArray(frame.entries) && frame.entries.every(row => row && typeof row.id === "string" && typeof row.name === "string" && ["restore", "id-conflict", "duplicate", "skip"].includes(row.disposition))))) {
                root.terminal = frame;
                return;
            }
            if (root.restoring && frame.type === "done" && typeof frame.ok === "boolean") {
                root.terminal = frame;
                return;
            }
            if (root.phase === "restoring" && frame.type === "calendar" && typeof frame.id === "string" && typeof frame.name === "string" && ["imported", "skipped", "color-updated", "sync-uncertain"].includes(frame.outcome)) {
                root.results = root.results.concat([frame]);
                return;
            }
            if (root.phase === "restoring" && frame.type === "review" && typeof frame.id === "string" && /^[a-f0-9]{32}$/.test(frame.token) && Array.isArray(frame.conflicts) && frame.conflicts.length > 0 && frame.conflicts.every(c => c && typeof c.uid === "string" && typeof c.revision === "string" && c.local && c.remote) && Array.isArray(frame.choices)) {
                root.conversionError = "";
                root.conversionChoices = frame.choices;
                root.conversionIndex = Math.max(0, frame.conflicts.findIndex(c => !frame.choices.some(item => item?.uid === c.uid)));
                root.conversionSession = Object.assign({
                    phase: "review",
                    name: root.preview?.entries.find(row => row.id === frame.id)?.name ?? frame.id
                }, frame);
                root.phase = "review";
                return;
            }
        }
        root.badReply = true;
        // Invalid control output could otherwise leave the helper waiting for input.
        worker.running = false;
    }

    function ended(code) {
        if (!root.busy)
            return;
        const restore = root.restoring;
        const reply = !root.badReply && root.terminal?.ok === (code === 0) ? root.terminal : null;
        root.preview = !restore && reply?.ok ? reply : null;
        root.conversionSession = null;
        root.phase = restore ? "result" : reply?.ok ? "preview" : "idle";
        root.operation = "";
        root.message = reply?.ok ? "" : typeof reply?.message === "string" ? reply.message : restore ? "Import interrupted. Check Manage calendars; server changes may already have occurred." : "ZIP import helper unavailable. Rebuild or update Calendar.";
        if (root.registry.importOwner === root)
            root.registry.importOwner = null;
        if (restore)
            root.finished();
    }

    property Process importProcess: Process {
        id: worker
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => root.receive(data)
        }
        onExited: (exitCode, exitStatus) => root.ended(exitCode)
        onRunningChanged: {
            if (!running && root.busy) {
                const action = root.operation;
                Qt.callLater(() => {
                    if (!worker.running && root.operation === action)
                        root.ended(-1);
                });
            }
        }
    }
}
