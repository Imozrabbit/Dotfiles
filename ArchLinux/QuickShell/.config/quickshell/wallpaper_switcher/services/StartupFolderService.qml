pragma ComponentBehavior: Bound

import QtCore
import QtQml
import Quickshell
import Quickshell.Io

import qs.core as Core
import "../core/WallpaperFiles.js" as WallpaperFiles

Scope {
    id: root

    required property Core.AppState appState
    required property string statePath

    property string bookmarkPath: ""
    property bool initializing: true
    readonly property bool saving: bookmark_process.pending && !root.initializing
    readonly property url picturesFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)

    signal errorOccurred(string message)

    Component.onCompleted: root.runBookmarkCommand([])

    function setBookmark(folder: string): void {
        if (root.initializing || root.saving)
            return;
        root.runBookmarkCommand([folder]);
    }

    function runBookmarkCommand(extra_arguments): void {
        bookmark_process.command = [Quickshell.shellPath("scripts/apply.sh"), "--startup-folder", root.statePath, ...extra_arguments];
        bookmark_process.pending = true;
        bookmark_process.running = true;
    }

    function finishBookmark(bookmark, error: string): void {
        if (bookmark !== null)
            root.bookmarkPath = bookmark.path;
        else
            root.errorOccurred(error || (root.initializing ? "Could not read the startup folder." : "Could not save the startup folder."));

        bookmark_process.pending = false;
        if (!root.initializing)
            return;

        if (bookmark && bookmark.url !== "") {
            root.appState.chosen_wallpaper_folder = bookmark.url;
            root.initializing = false;
        } else if (StandardPaths.locate(StandardPaths.PicturesLocation, ".", StandardPaths.LocateDirectory).toString() !== "") {
            root.finishPictures("");
        } else {
            create_pictures.running = true;
        }
    }

    function finishPictures(error: string): void {
        if (error !== "")
            root.errorOccurred(error);
        else
            root.appState.chosen_wallpaper_folder = root.picturesFolder;
        root.initializing = false;
    }

    Process {
        id: bookmark_process

        property bool pending: false

        stdout: StdioCollector {
            id: bookmark_result
        }
        stderr: StdioCollector {
            id: bookmark_errors
        }

        onExited: (exit_code, exit_status) => {
            let bookmark = null;
            if (exit_code === 0 && exit_status === 0) {
                try {
                    const result = JSON.parse(bookmark_result.text);
                    if (result && typeof result.path === "string" && typeof result.url === "string")
                        bookmark = result;
                } catch (error) {
                    root.finishBookmark(null, "Invalid startup folder response.");
                    return;
                }
            }
            root.finishBookmark(bookmark, bookmark_errors.text.trim());
        }

        onRunningChanged: {
            if (!bookmark_process.running && bookmark_process.pending)
                root.finishBookmark(null, "Could not start the startup folder helper.");
        }
    }

    Process {
        id: create_pictures

        command: ["mkdir", "-p", "--", WallpaperFiles.localPath(root.picturesFolder)]

        stderr: StdioCollector {
            id: pictures_errors
        }

        onExited: (exit_code, exit_status) => {
            const success = exit_code === 0 && exit_status === 0;
            root.finishPictures(success ? "" : pictures_errors.text.trim() || "Could not create the Pictures folder.");
        }

        onRunningChanged: {
            if (!create_pictures.running && root.initializing)
                root.finishPictures("Could not create the Pictures folder: mkdir could not start.");
        }
    }
}
