//@ pragma StateDir $BASE/quickshell
// This file does the following:
// 1. creates Theme
// 2. creates AppState
// 3. creates MainWindow
// 4. finds the selected ShellScreen
// 5. creates MonitorContour on that screen
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland

import qs.core as Core
import qs.overlays as Overlays
import qs.services as Services
import qs.ui as Ui

Scope {
    id: root

    // Shared application configuration.
    Core.Theme {
        id: ui_theme
    }

    // Shared mutable application state.
    Core.AppState {
        id: app_state

        monitors: Array.from(Hyprland.monitors.values)
    }

    readonly property ShellScreen selected_screen: {
        if (app_state.chosen_monitor_index < 0)
            return null;

        for (const screen of Quickshell.screens) {
            const monitor = Hyprland.monitorFor(screen);

            if (monitor && monitor.name === app_state.chosen_monitor_name)
                return screen;
        }

        return null;
    }

    Services.WallpaperService {
        id: wallpaper_service

        appState: app_state
    }

    Services.StartupFolderService {
        id: startup_folder_service

        appState: app_state
        statePath: wallpaper_service.statePath
        onErrorOccurred: message => wallpaper_service.applyMessage = message
    }

    Ui.MainWindow {
        id: main_window

        theme: ui_theme
        appState: app_state
        wallpaperService: wallpaper_service
        startupFolderService: startup_folder_service
        onFlashRequested: {
            flashing.flash();
        }

        onPreviewRequested: {
            wallpaper_preview.togglePreview();
        }
    }

    Overlays.MonitorContour {
        id: flashing

        theme: ui_theme
        targetScreen: root.selected_screen

        visible: root.selected_screen !== null
    }

    Overlays.WallpaperPreview {
        id: wallpaper_preview

        appState: app_state
        theme: ui_theme
        previewScreen: root.selected_screen
    }
}
