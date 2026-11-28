import Quickshell
import Quickshell.Wayland
import QtQuick

import qs.core as Core

PanelWindow {
    id: root

    required property Core.Theme theme
    required property Core.AppState appState

    property ShellScreen previewScreen: null
    readonly property bool can_preview: root.previewScreen !== null && root.appState.chosen_wallpaper_url.toString() !== "" && root.appState.effective_mode !== ""
    onCan_previewChanged: {
        if (!root.can_preview)
            root.appState.if_preview = false;
    }

    exclusiveZone: 0
    visible: root.can_preview && root.appState.if_preview
    color: "black"

    WlrLayershell.namespace: "quickshell-wallpaper-preview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    screen: previewScreen

    function togglePreview(): void {
        root.appState.if_preview = root.can_preview && !root.appState.if_preview;
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Image {
        id: preview_image
        anchors.fill: parent

        source: root.appState.chosen_wallpaper_url
        clip: true
        asynchronous: true
        focus: true
        Keys.onEscapePressed: root.appState.if_preview = false

        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter

        fillMode: root.appState.imageFillMode
    }

    // Handle loading and error message
    Text {
        anchors.centerIn: parent
        z: 1
        visible: preview_image.status === Image.Loading
        text: "Loading preview..."
        color: root.theme.mainColor
    }
    Text {
        anchors.centerIn: parent
        z: 1
        visible: preview_image.status === Image.Error
        text: "Failed to load preview"
        color: root.theme.mainColor
    }

    // Click anywhere to close the preview.
    MouseArea {
        anchors.fill: parent
        onClicked: root.appState.if_preview = false
    }
    // Disable shortcuts
    ShortcutInhibitor {
        window: root
        enabled: root.visible
    }
}
