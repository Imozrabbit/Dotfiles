import QtQuick
import Quickshell.Io

QtObject {
    id: root

    required property string directoryPath
    property string directoryError: ""
    property var entries: []
    property bool ready: false
    property string fileError: ""
    readonly property string loadError: root.directoryError || root.fileError
    readonly property string unavailableMessage: root.loadError || "Reminder urgency state is not ready"
    property bool writeFinished: false
    property string writeError: ""

    function isUrgent(calendarId, uid, minutesBefore) {
        return root.entries.some(entry => entry.calendarId === calendarId && entry.uid === uid && entry.minutesBefore === minutesBefore);
    }

    function saveEvent(event, urgencyChoices, previousCalendarId, syncedUid) {
        const calendarId = event.calendarId;
        const uid = syncedUid || event.uid;
        const previousId = previousCalendarId || calendarId;
        const previous = root.entries.filter(entry => entry.calendarId === previousId && entry.uid === uid);
        const leads = event.reminders.map(reminder => reminder.minutesBefore);
        if (!root.ready && leads.some(value => typeof urgencyChoices?.[value] === "boolean"))
            return root.unavailableMessage;
        const minutes = leads.filter(value => urgencyChoices?.[value] ?? previous.some(entry => entry.minutesBefore === value));
        if (previousId === calendarId && minutes.length === previous.length && previous.every(entry => minutes.includes(entry.minutesBefore)))
            return "";
        const remaining = root.entries.filter(entry => entry.uid !== uid || (entry.calendarId !== calendarId && entry.calendarId !== previousId));
        if (minutes.length === 0 && remaining.length === root.entries.length)
            return "";
        return root.write(remaining.concat(minutes.map(minutesBefore => ({
                    calendarId,
                    uid,
                    minutesBefore
                }))));
    }

    function forget(calendarId, uid) {
        const remaining = root.entries.filter(entry => entry.calendarId !== calendarId || (uid !== undefined && entry.uid !== uid));
        if (remaining.length === root.entries.length)
            return;
        const error = root.write(remaining);
        if (error)
            console.error(error);
    }

    function accept(entries) {
        root.entries = entries;
        root.fileError = "";
        root.ready = true;
    }

    function reject(message) {
        root.entries = [];
        root.ready = false;
        root.fileError = message;
        console.error(message);
    }

    function load(text) {
        let document;
        try {
            document = JSON.parse(text);
        } catch (error) {
            root.reject("Reminder urgency state is malformed");
            return;
        }
        if (document?.version !== 1 || !Array.isArray(document.entries) || document.entries.some(entry => !entry || typeof entry !== "object" || Object.keys(entry).length !== 3 || typeof entry.calendarId !== "string" || !entry.calendarId || typeof entry.uid !== "string" || !entry.uid || !Number.isSafeInteger(entry.minutesBefore) || entry.minutesBefore < 0)) {
            root.reject("Reminder urgency state has an invalid format");
            return;
        }
        root.accept(document.entries);
    }

    function write(entries) {
        if (!root.ready)
            return root.unavailableMessage;
        root.writeFinished = false;
        root.writeError = "";
        root.stateFile.setText(JSON.stringify({
            version: 1,
            entries
        }, null, 2) + "\n");
        if (!root.writeFinished || root.writeError)
            return root.writeError || "Reminder urgency write did not complete";
        root.entries = entries;
        return "";
    }

    property FileView stateFile: FileView {
        path: root.directoryPath ? root.directoryPath + "/reminder-urgency.json" : ""
        preload: true
        atomicWrites: true
        blockWrites: true
        watchChanges: true
        printErrors: false
        onLoaded: if (root.directoryPath)
            root.load(text())
        onFileChanged: reload()
        onLoadFailed: error => {
            if (!root.directoryPath)
                return;
            if (error === FileViewError.FileNotFound)
                root.accept([]);
            else
                root.reject("Could not load reminder urgency: " + FileViewError.toString(error));
        }
        onSaved: root.writeFinished = true
        onSaveFailed: error => {
            root.writeFinished = true;
            root.writeError = "Could not write reminder urgency: " + FileViewError.toString(error);
        }
    }
}
