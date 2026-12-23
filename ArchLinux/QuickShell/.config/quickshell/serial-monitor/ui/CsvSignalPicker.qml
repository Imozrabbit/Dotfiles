pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Popup {
    id: picker

    signal submitted(var selected)
    signal canceled
    signal keepInput
    required property bool closing
    required property string inputPath
    property bool fromRecording: false
    property int selectedCount: 0
    property int usableCount: 0
    property string error: ""
    property bool accepted: false

    objectName: "csvPicker"
    anchors.centerIn: Overlay.overlay
    width: Math.min(460, (Overlay.overlay?.width ?? 484) - 24)
    height: Math.min((Overlay.overlay?.height ?? 560) - 24, 168 + Math.min(9, options.count) * 36 + (error ? 40 : 0) + (fromRecording && closing ? 54 : 0))
    padding: (Overlay.overlay?.height ?? 560) < 360 ? 8 : 16
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape
    onAboutToShow: accepted = false
    onClosed: {
        if (!accepted)
            canceled();
    }
    background: Rectangle {
        radius: 10
        color: Theme.panel
        border.color: Theme.line
    }

    function load(columns: var, recording: bool): void {
        fromRecording = recording;
        error = "";
        options.clear();
        let usable = 0;
        for (const column of columns) {
            options.append({
                label: column.label,
                values: column.values,
                chosen: true
            });
            if (column.values > 0)
                ++usable;
        }
        selectedCount = options.count;
        usableCount = usable;
        list.currentIndex = 0;
        list.positionViewAtBeginning();
    }

    function select(index: int, chosen: bool): void {
        const entry = options.get(index);
        if (entry.chosen === chosen)
            return;
        selectedCount += chosen ? 1 : -1;
        if (entry.values > 0)
            usableCount += chosen ? 1 : -1;
        options.setProperty(index, "chosen", chosen);
    }

    function selectAll(chosen: bool): void {
        for (let i = 0; i < options.count; ++i)
            select(i, chosen);
    }

    ListModel {
        id: options
    }

    contentItem: ColumnLayout {
        spacing: picker.padding / 2

        Text {
            text: !options.count ? "Cannot read recording" : picker.fromRecording ? "Recording · Select CSV signals" : "Snapshot · Select CSV signals"
            font.family: Theme.sans
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: Theme.text
        }
        RowLayout {
            visible: options.count > 0
            spacing: 4
            ActionButton {
                objectName: "csvSelectAll"
                text: "Select all"
                flat: true
                enabled: picker.selectedCount < options.count
                onClicked: picker.selectAll(true)
            }
            ActionButton {
                objectName: "csvClearAll"
                text: "Clear all"
                flat: true
                enabled: picker.selectedCount > 0
                onClicked: picker.selectAll(false)
            }
            Item {
                Layout.fillWidth: true
            }
            Text {
                text: picker.selectedCount + " of " + options.count + " selected"
                font.family: Theme.sans
                font.pixelSize: 12
                color: Theme.secondary
            }
        }

        ListView {
            id: list
            objectName: "csvSignals"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            focus: true
            model: options
            ScrollBar.vertical: ScrollBar {}
            Keys.onSpacePressed: {
                if (currentItem)
                    (currentItem as CheckBox).click();
            }
            delegate: CheckBox {
                id: box
                required property int index
                required property string label
                required property double values
                required property bool chosen
                width: list.width - 12
                height: 36
                checked: chosen
                text: label
                focusPolicy: Qt.ClickFocus
                Accessible.name: label + ", " + countText.text
                onToggled: {
                    list.currentIndex = index;
                    picker.select(index, checked);
                }
                palette.highlight: Theme.accent
                palette.base: Theme.canvas
                palette.text: Theme.text
                background: Rectangle {
                    radius: 5
                    color: box.hovered ? Theme.hover : Theme.canvas
                    border.color: list.activeFocus && box.ListView.isCurrentItem ? Theme.accent : "transparent"
                }
                contentItem: RowLayout {
                    Item {
                        implicitWidth: box.indicator.width + box.spacing
                    }
                    Text {
                        id: nameText
                        Layout.fillWidth: true
                        text: box.label
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: Theme.mono
                        font.pixelSize: 13
                        color: box.checked ? Theme.text : Theme.muted
                        Hint {
                            visible: box.hovered && nameText.truncated
                            text: box.label
                        }
                    }
                    Text {
                        id: countText
                        text: box.values + (box.values === 1 ? " value" : " values")
                        font.family: Theme.sans
                        font.pixelSize: 12
                        color: Theme.secondary
                    }
                }
            }
        }
        Text {
            id: failure
            Layout.fillWidth: true
            visible: text !== ""
            text: picker.error
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: Theme.amber
            font.pixelSize: 12
        }
        Text {
            id: notice
            Layout.fillWidth: true
            visible: picker.fromRecording && picker.closing
            text: "Closing without export ends retry. Any raw input stays at " + picker.inputPath
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            color: Theme.secondary
            font.pixelSize: 12
        }
        RowLayout {
            ActionButton {
                objectName: "csvKeep"
                visible: notice.visible
                text: "Close without export"
                flat: true
                onClicked: picker.keepInput()
            }
            Item {
                Layout.fillWidth: true
            }
            ActionButton {
                objectName: "csvCancel"
                text: "Cancel"
                flat: true
                onClicked: picker.close()
            }
            ActionButton {
                objectName: "csvSave"
                text: picker.error ? "Retry" : "Save CSV"
                highlighted: true
                enabled: picker.usableCount > 0 || (picker.fromRecording && !options.count && picker.error !== "")
                onClicked: {
                    const selected = [];
                    for (let i = 0; i < options.count; ++i) {
                        if (options.get(i).chosen)
                            selected.push(i);
                    }
                    picker.submitted(selected);
                }
            }
        }
    }
}
