pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import "../common/Theme.js" as Theme

Item {
    id: root
    property QtObject appearance: null
    readonly property var style: root.appearance || Theme

    required property string label
    required property var model
    required property int currentIndex
    required property string displayText
    property bool editable: false
    property string text: ""
    property bool expanded: false
    property bool invalid: false
    property bool padNumbers: false
    property bool trimModelEnds: true
    property string chevronText: ""
    property int chevronPixelSize: 17
    readonly property int labelHeight: root.label.length > 0 ? 14 : 0
    readonly property int collapsedHeight: 34
    readonly property int popupIndex: Math.max(0, Math.min(currentIndex, model.length - 1))
    readonly property int availableRowsAbove: popupIndex
    readonly property int availableRowsBelow: Math.max(0, model.length - popupIndex - 1)
    readonly property int visibleRowsAbove: trimModelEnds ? Math.min(availableRowsAbove, Math.max(1, 2 - availableRowsBelow)) : 2
    readonly property int visibleRowsBelow: trimModelEnds ? Math.min(availableRowsBelow, 2 - visibleRowsAbove) : 2
    readonly property int visibleRowCount: visibleRowsAbove + 1 + visibleRowsBelow

    signal expansionRequested
    signal collapseRequested
    signal selectionRequested(int index, var value)
    signal textEdited(string text)

    function positionPopup() {
        const position = root.mapToItem(wheelPopup.parent, 0, root.labelHeight - root.visibleRowsAbove * root.collapsedHeight);
        wheelPopup.x = position.x;
        wheelPopup.y = position.y;
    }

    height: labelHeight + collapsedHeight

    Text {
        x: 5
        width: parent.width - x
        height: root.labelHeight
        text: root.label
        color: root.style.textMuted
        font.pixelSize: 8
        font.letterSpacing: 0.8
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    Rectangle {
        id: collapsedField

        x: 0
        y: root.labelHeight
        width: parent.width
        height: root.collapsedHeight
        radius: root.style.radius
        color: fieldMouse.pressed || chevronMouse.pressed ? Qt.darker(root.style.surfaceRaised, 1.2) : root.style.background
        border.width: 1
        border.color: root.invalid ? root.style.currentTime : root.style.border

        Text {
            visible: !root.editable
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.right: pickerChevron.left
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            text: root.displayText
            color: root.style.text
            font.family: root.style.fontMono
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        Controls.TextField {
            visible: root.editable
            anchors.fill: parent
            rightPadding: 30
            leftPadding: 7
            text: root.text
            color: root.style.text
            placeholderTextColor: root.style.textMuted
            selectionColor: root.style.accent
            selectedTextColor: root.style.background
            font.family: root.style.fontMono
            font.pixelSize: 12
            horizontalAlignment: TextInput.AlignHCenter
            background: Item {}
            Keys.onEscapePressed: event => {
                if (root.expanded)
                    root.collapseRequested();
                else
                    collapsedField.forceActiveFocus();
                event.accepted = true;
            }
            onTextEdited: root.textEdited(text)
        }

        Text {
            id: pickerChevron

            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            text: root.chevronText
            color: root.style.textMuted
            font.family: root.style.font
            font.pixelSize: root.chevronPixelSize
            font.weight: Font.DemiBold
        }

        MouseArea {
            id: fieldMouse
            visible: !root.editable
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.expansionRequested()
        }

        MouseArea {
            id: chevronMouse
            visible: root.editable
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 28
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.expansionRequested()
        }
    }

    Controls.Popup {
        id: wheelPopup

        // Keep popup attached to the field when PanelWindow recreates its window.
        parent: root
        z: 1000
        width: root.width
        height: root.visibleRowCount * root.collapsedHeight
        padding: 0
        modal: false
        dim: false
        clip: true
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
        background: Rectangle {
            radius: root.style.radius
            color: root.style.background
            border.width: 1
            border.color: root.invalid ? root.style.currentTime : root.style.border
        }
        contentItem: Item {
            clip: true

            Loader {
                x: 0
                y: -(2 - root.visibleRowsAbove) * root.collapsedHeight
                width: parent.width
                height: 5 * root.collapsedHeight
                active: wheelPopup.visible
                sourceComponent: wheelComponent
            }
        }
        onClosed: {
            if (root.expanded)
                root.collapseRequested();
        }
    }

    onExpandedChanged: {
        if (root.expanded && !wheelPopup.opened) {
            root.positionPopup();
            wheelPopup.open();
        } else if (!root.expanded && wheelPopup.opened) {
            wheelPopup.close();
        }
    }

    onVisibleRowsAboveChanged: {
        if (wheelPopup.opened)
            root.positionPopup();
    }

    Component {
        id: wheelComponent

        Controls.Tumbler {
            id: valueWheel

            property bool ready: false

            model: root.model
            currentIndex: root.popupIndex
            visibleItemCount: 5
            wrap: false

            WheelHandler {
                target: null

                onWheel: event => {
                    const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y;
                    if (delta !== 0)
                        valueWheel.currentIndex = Math.max(0, Math.min(root.model.length - 1, valueWheel.currentIndex + (delta < 0 ? 1 : -1)));
                    event.accepted = true;
                }
            }

            background: Item {
                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    height: 27
                    radius: Math.max(0, root.style.radius - 2)
                    color: root.style.surfaceRaised
                }
            }
            delegate: Text {
                id: wheelEntry
                required property int index
                required property var modelData

                text: root.padNumbers && typeof modelData === "number" ? String(modelData).padStart(2, "0") : String(modelData)
                color: wheelEntryTap.pressed ? Qt.darker(root.style.text, 1.2) : Math.abs(Controls.Tumbler.displacement) < 0.5 ? root.style.text : root.style.textMuted
                opacity: Math.max(0.35, 1 - Math.abs(Controls.Tumbler.displacement) * 0.24)
                font.family: typeof modelData === "number" ? root.style.fontMono : root.style.font
                font.pixelSize: 12
                font.weight: Math.abs(Controls.Tumbler.displacement) < 0.5 ? Font.DemiBold : Font.Normal
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    id: wheelEntryTap
                    onTapped: {
                        if (valueWheel.currentIndex === wheelEntry.index)
                            root.selectionRequested(wheelEntry.index, root.model[wheelEntry.index]);
                        else
                            valueWheel.currentIndex = wheelEntry.index;
                        root.collapseRequested();
                    }
                }
            }
            Component.onCompleted: ready = true
            onCurrentIndexChanged: {
                if (ready && currentIndex >= 0 && currentIndex < root.model.length)
                    root.selectionRequested(currentIndex, root.model[currentIndex]);
            }
        }
    }
}
