pragma ComponentBehavior: Bound
import QtQml
import Quickshell.Io

QtObject {
    id: root
    required property Service service

    function emitSnapshot(requestId: var): void {
        handler.notificationStateSnapshot(JSON.stringify({
            dnd: handler.dnd,
            hasHistory: handler.hasHistory,
            requestId
        }));
    }

    readonly property IpcHandler ipc: IpcHandler {
        id: handler
        target: "notifications"
        readonly property bool dnd: root.service.dnd
        readonly property bool hasHistory: root.service.entries.length > 0
        signal dndStateChanged(enabled: bool)
        signal historyStateChanged(present: bool)
        signal notificationStateSnapshot(payload: string)

        onDndChanged: {
            handler.dndStateChanged(handler.dnd);
            root.emitSnapshot(null);
        }
        onHasHistoryChanged: {
            handler.historyStateChanged(handler.hasHistory);
            root.emitSnapshot(null);
        }

        function requestNotificationState(requestId: string): bool {
            if (!/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(requestId))
                return false;
            root.emitSnapshot(requestId);
            return true;
        }

        function setDnd(enabled: bool): bool {
            return root.service.setDnd(enabled);
        }

        function toggleDnd(): bool {
            return root.service.toggleDnd();
        }
    }
}
