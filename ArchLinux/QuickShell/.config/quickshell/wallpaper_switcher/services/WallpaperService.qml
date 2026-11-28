pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQml

import qs.core as Core

Scope {
    id: root

    required property Core.AppState appState
    readonly property string statePath: Quickshell.statePath("wallpapers.json")
    readonly property bool applying: apply_process.pending
    property string applyMessage: ""

    function refresh() {
        const folder_to_refresh = root.appState.chosen_wallpaper_folder;
        if (folder_to_refresh.toString() === "")
            return;
        root.appState.chosen_wallpaper_folder = "";
        root.reset();
        Qt.callLater(function () {
            root.appState.chosen_wallpaper_folder = folder_to_refresh;
        });
    }

    function reset() {
        root.appState.chosen_wallpaper_url = "";
        root.appState.chosen_wallpaper = "";
    }

    function apply(wallpaperUtility, monitor_name, wallpaper_path, fit_mode) {
        if (root.applying)
            return;

        const path = wallpaper_path.toString();
        root.applyMessage = "";
        apply_process.command = [Quickshell.shellPath("scripts/apply.sh"), root.statePath, wallpaperUtility, monitor_name, path, fit_mode];
        apply_process.pending = true;
        apply_process.running = true;
    }

    Process {
        id: apply_process

        property bool pending: false

        stderr: StdioCollector {
            id: apply_errors
        }

        onExited: (exit_code, exit_status) => {
            const details = apply_errors.text.trim();
            root.applyMessage = details || (exit_code !== 0 || exit_status !== 0 ? "Wallpaper application failed." : "");
            apply_process.pending = false;
        }

        onRunningChanged: {
            if (!apply_process.running && apply_process.pending) {
                root.applyMessage = "Could not start the wallpaper apply script.";
                apply_process.pending = false;
            }
        }
    }

    Connections {
        target: Quickshell

        // Suppress every successful reload's popup window
        function onReloadCompleted() {
            Quickshell.inhibitReloadPopup();
        }
    }
}
