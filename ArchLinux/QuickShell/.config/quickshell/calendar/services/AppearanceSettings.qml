import QtQuick
import Quickshell
import Quickshell.Io
import "../common/Theme.js" as Theme
import "../common/Appearance.js" as Appearance

QtObject {
    id: root

    readonly property string filePath: Quickshell.env("HOME") ? Quickshell.env("HOME") + "/.config/quickshell/calendar-local.json" : ""
    readonly property var defaults: Theme.defaultConfig()
    property var values: root.defaults
    property bool ready: false
    property string errorMessage: ""
    readonly property color background: root.values.colors.background
    readonly property color surface: root.values.colors.surface
    readonly property color surfaceRaised: root.values.colors.surfaceRaised
    readonly property color border: root.values.colors.border
    readonly property color grid: root.values.colors.grid
    readonly property color text: root.values.colors.text
    readonly property color textMuted: root.values.colors.textMuted
    readonly property color accent: root.values.colors.accent
    readonly property color warning: root.values.colors.warning
    readonly property color currentTime: root.values.colors.currentTime
    readonly property color holiday: root.values.colors.holiday
    readonly property var monthColors: root.values.colors.months
    readonly property string font: root.values.fonts.regular
    readonly property string fontMono: root.values.fonts.mono
    readonly property int radius: root.values.layout.cornerRadius
    readonly property int spacing: root.values.layout.headerGroupSpacing
    readonly property var window: root.values.window
    readonly property var layout: root.values.layout
    readonly property var views: root.values.views
    signal applied(var changed)

    function accept(candidate, errors) {
        const changed = Appearance.changes(root.values, candidate);
        root.values = candidate;
        root.ready = true;
        root.errorMessage = errors.slice(0, 6).join("; ");
        if (root.errorMessage)
            console.warn("Calendar appearance: " + root.errorMessage);
        root.applied(changed);
    }

    function loadText(text) {
        root.missingTimer.stop();
        const parsed = Appearance.parse(text, root.defaults, root.values);
        root.accept(parsed.values, parsed.errors);
    }

    property Timer missingTimer: Timer {
        interval: 120
        onTriggered: root.accept(root.defaults, [])
    }

    property FileView configFile: FileView {
        path: root.filePath
        preload: true
        printErrors: false
        watchChanges: true
        onLoaded: root.loadText(text())
        onFileChanged: reload()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                if (!root.ready)
                    root.accept(root.defaults, []);
                else
                    root.missingTimer.restart();
            } else {
                root.missingTimer.stop();
                root.accept(root.values, ["Could not load appearance settings: " + FileViewError.toString(error)]);
            }
        }
    }
}
