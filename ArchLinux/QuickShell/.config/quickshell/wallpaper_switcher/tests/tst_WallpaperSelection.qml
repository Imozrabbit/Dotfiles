import QtCore
import QtQuick
import QtTest

import qs.core as Core
import "../ui" as Ui
import "../ui/controls" as Controls

TestCase {
    name: "WallpaperSelection"
    width: 360
    height: 180
    visible: true
    when: windowShown

    readonly property url home_url: StandardPaths.writableLocation(StandardPaths.HomeLocation)

    Component {
        id: app_state
        Core.AppState {}
    }

    Component {
        id: search_field
        Ui.SearchField {
            theme: Core.Theme {}
            appState: Core.AppState {}
            sidebar_opened: false
        }
    }

    Component {
        id: fit_mode_picker
        Controls.FitModeComboBox {
            theme: Core.Theme {}
            appState: Core.AppState {}
        }
    }

    Component {
        id: utility_picker
        Controls.WallpaperEngineComboBox {
            theme: Core.Theme {}
            appState: Core.AppState {}
        }
    }

    Component {
        id: monitor_picker
        Controls.MonitorComboBox {
            theme: Core.Theme {}
            appState: Core.AppState {}
        }
    }

    Component {
        id: wallpaper_grid
        Ui.WallpaperGrid {
            width: 360
            height: 180
            theme: Core.Theme {}
            appState: Core.AppState {}
            grid_filter: ["*.png"]
        }
    }

    Component {
        id: finder
        Ui.Sidebar {
            theme: Core.Theme {}
            appState: Core.AppState {}
        }
    }

    function test_initial_folder_is_home_until_startup_lookup() {
        const state = createTemporaryObject(app_state, this);
        compare(state.chosen_wallpaper_folder.toString(), home_url.toString());
    }

    function test_finder_bookmark_toggles_for_the_browsed_folder() {
        const sidebar = createTemporaryObject(finder, this);
        sidebar.open();
        tryCompare(sidebar, "opened", true);
        const button = findChild(sidebar.contentItem, "startupFolderBookmark");
        verify(button, "Finder should have a bookmark button");

        const requests = [];
        sidebar.bookmarkRequested.connect(path => requests.push(path));
        sidebar.current_folder = home_url.toString() + "/Pictures/Bookmarked";
        const expected_path = decodeURIComponent(home_url.toString().slice(7)) + "/Pictures/Bookmarked";
        mouseClick(button);
        compare(requests, [expected_path]);

        sidebar.startupFolder = expected_path;
        mouseClick(button);
        compare(requests, [expected_path, ""]);

        sidebar.current_folder = home_url.toString() + "/Pictures";
        const list = findChild(sidebar.contentItem, "finderEntries");
        tryVerify(() => list.itemAtIndex(0) && list.itemAtIndex(1));
        const saved = findChild(list.itemAtIndex(0), "startupFolderMarker");
        const other = findChild(list.itemAtIndex(1), "startupFolderMarker");
        verify(saved.visible);
        verify(!other.visible);
    }

    function test_wallpaper_grid_sizes_data() {
        return [
            {
                tag: "wide",
                folder: "Pictures/Wallpaper/hyprpaper/3440x1440",
                width: 320,
                height: 180
            },
            {
                tag: "portrait",
                folder: "Pictures/Wallpaper/hyprpaper/1080x1920",
                width: 180,
                height: 360
            },
            {
                tag: "narrow portrait",
                folder: "Pictures/Wallpaper/hyprpaper/515x1920",
                width: 145,
                height: 360
            },
            {
                tag: "outside the library",
                folder: "Pictures/1080x1920",
                width: 320,
                height: 180
            }
        ];
    }

    function test_wallpaper_grid_sizes(data) {
        const grid = createTemporaryObject(wallpaper_grid, this);
        const view = Array.from(grid.children).find(child => child.cellWidth !== undefined);
        verify(view);

        grid.appState.chosen_wallpaper_folder = home_url.toString() + "/" + data.folder;
        compare(Qt.size(view.cellWidth, view.cellHeight), Qt.size(data.width, data.height));
    }

    function test_startup_leaves_utility_and_fit_mode_unselected() {
        const utility = createTemporaryObject(utility_picker, this);
        const picker = createTemporaryObject(fit_mode_picker, this);
        const fit = picker.children[0];

        compare(utility.currentIndex, -1);
        compare(fit.currentIndex, -1);
        verify(!fit.enabled);

        picker.appState.chosen_utility = "swaybg";
        verify(fit.enabled);
        compare(fit.currentIndex, -1);

        fit.forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(picker.appState.chosen_mode, "stretch");
    }

    function test_monitor_list_does_not_select_its_first_entry() {
        const monitor = createTemporaryObject(monitor_picker, this);
        const state = monitor.appState;
        state.monitors = [
            {
                name: "DP-2"
            },
            {
                name: "DP-1"
            }
        ];

        compare(monitor.count, 2);
        compare(state.chosen_monitor_name, "");
        compare(monitor.displayText, "Select Monitor");
        compare(monitor.currentIndex, -1);

        mouseClick(monitor);
        tryCompare(monitor.popup, "opened", true);
        const list = monitor.popup.contentItem;
        tryVerify(() => list.itemAtIndex(0) !== null);
        mouseClick(list.itemAtIndex(0));

        compare(state.chosen_monitor_name, "DP-2");
        compare(monitor.displayText, "DP-2");
    }

    function test_disconnecting_selected_monitor_clears_selection() {
        const monitor = createTemporaryObject(monitor_picker, this);
        const state = monitor.appState;
        state.monitors = [
            {
                name: "DP-1"
            },
            {
                name: "DP-2"
            }
        ];
        state.chosen_monitor_name = "DP-1";
        state.monitors = [
            {
                name: "DP-3"
            },
            {
                name: "DP-2"
            }
        ];

        compare(state.chosen_monitor_name, "");
        compare(monitor.currentIndex, -1);
        compare(monitor.displayText, "Select Monitor");
    }

    function test_reordered_monitors_keep_the_selected_connector() {
        const monitor = createTemporaryObject(monitor_picker, this);
        const state = monitor.appState;
        const first = {
            name: "DP-1"
        };
        const second = {
            name: "DP-2"
        };
        state.monitors = [first, second];
        state.chosen_monitor_name = "DP-1";
        state.monitors = [second, first];

        compare(state.chosen_monitor_name, "DP-1");
        compare(monitor.currentIndex, 1);
        compare(monitor.displayText, "DP-1");
    }

    function test_hyprpaper_fill_stretches_preview() {
        const state = createTemporaryObject(app_state, this);
        state.chosen_utility = "hyprpaper";
        state.chosen_mode = "Fill";

        compare(state.imageFillMode, Image.Stretch);
    }

    function test_hyprlock_shows_cover_without_allowing_fit_mode_changes() {
        const picker = createTemporaryObject(fit_mode_picker, this);
        const combo = picker.children[0];
        const state = picker.appState;
        verify(state.utilities.includes("hyprlock"));

        state.chosen_mode = "stretch";
        state.chosen_utility = "hyprlock";
        compare(combo.count, 1);
        compare(combo.displayText, "Cover");
        compare(combo.enabled, false);
        compare(state.imageFillMode, Image.PreserveAspectCrop);

        state.chosen_utility = "swaybg";
        compare(combo.count, 5);
        compare(combo.displayText, "stretch");
        compare(combo.enabled, true);
        compare(state.imageFillMode, Image.Stretch);
    }

    function test_grid_lists_gif_and_avif() {
        const search = createTemporaryObject(search_field, this);

        verify(search.grid_filter.includes("*.gif"));
        verify(search.grid_filter.includes("*.avif"));
        compare(search.searchFilter(".AVIF"), ["*.avif"]);
    }
}
