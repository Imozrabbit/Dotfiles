pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

import qs.core as Core
import qs.services as Services

FloatingWindow {
    id: root

    required property Core.Theme theme
    required property Core.AppState appState
    required property Services.WallpaperService wallpaperService
    required property Services.StartupFolderService startupFolderService

    signal flashRequested
    signal previewRequested

    readonly property bool saving: root.wallpaperService.applying || root.startupFolderService.saving
    property bool quit_after_save: false

    onClosed: {
        if (root.saving)
            root.quit_after_save = true;
        else
            Qt.quit();
    }

    onSavingChanged: {
        if (root.quit_after_save && !root.saving)
            Qt.quit();
    }

    function toggleExplorer() {
        if (sidebar.visible)
            sidebar.close();
        else if (!root.startupFolderService.initializing)
            sidebar.open();
    }

    Shortcut {
        sequence: "Tab"
        context: Qt.WindowShortcut
        onActivated: root.toggleExplorer()
    }

    // Main window setup
    title: "wallpaper-switcher"
    color: theme.bg

    implicitWidth: 1000
    implicitHeight: 900

    // Remove focus from the search field when clicking outside it
    TapHandler {
        parent: root.contentItem
        onTapped: event_point => {
            if (sidebar.visible)
                return;
            const local_point = search_field.mapFromItem(root.contentItem, event_point.scenePosition);
            if (!search_field.contains(local_point)) {
                root.contentItem.forceActiveFocus(Qt.MouseFocusReason);
            }
        }
    }

    // Monitor and fit-mode selection
    SelectionRow {
        id: first_row

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right

            leftMargin: root.theme.gapLarge
            rightMargin: root.theme.gapLarge
            topMargin: root.theme.gapSmall
        }

        theme: root.theme
        appState: root.appState
        onFlashRequested: {
            root.flashRequested();
        }
    }

    WallpaperGrid {
        id: wallpaper_grid

        visible: !root.startupFolderService.initializing

        anchors {
            top: first_row.bottom
            left: parent.left
            right: parent.right
            bottom: search_field.top

            topMargin: root.theme.gapMedium
            leftMargin: root.theme.gapLarge
            rightMargin: root.theme.gapLarge
            bottomMargin: root.theme.gapMedium
        }

        theme: root.theme
        appState: root.appState

        onEmpty_area_tapped: {
            root.contentItem.forceActiveFocus(Qt.MouseFocusReason);
        }

        grid_filter: search_field.grid_filter
    }

    SearchField {
        id: search_field
        anchors {
            bottom: apply_message.top
            bottomMargin: root.theme.gapMedium
            horizontalCenter: parent.horizontalCenter
        }
        maximum_width: parent.width - root.theme.gapLarge * 20
        theme: root.theme
        appState: root.appState
        sidebar_opened: sidebar.visible
    }

    Text {
        id: apply_message

        anchors {
            left: last_row.left
            right: last_row.right
            bottom: last_row.top
            bottomMargin: visible ? root.theme.gapSmall : 0
        }

        text: root.wallpaperService.applyMessage
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
        visible: text !== ""
        height: visible ? implicitHeight : 0
        color: root.theme.mainColor
        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.normalText_fontSize
    }

    // Source folder path selection and action buttons
    SelectionFolder {
        id: last_row

        enabled: !root.startupFolderService.initializing

        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom

            leftMargin: root.theme.gapLarge
            rightMargin: root.theme.gapLarge
            bottomMargin: root.theme.gapMedium
        }

        theme: root.theme
        appState: root.appState
        wallpaperService: root.wallpaperService
        onExplorerRequested: root.toggleExplorer()
        onPreviewRequested: {
            root.previewRequested();
        }
    }

    Sidebar {
        id: sidebar
        theme: root.theme
        appState: root.appState
        interactive: !root.startupFolderService.initializing
        startupFolder: root.startupFolderService.bookmarkPath
        bookmarkBusy: root.startupFolderService.saving
        onBookmarkRequested: path => {
            root.wallpaperService.applyMessage = "";
            root.startupFolderService.setBookmark(path);
        }
    }
}
