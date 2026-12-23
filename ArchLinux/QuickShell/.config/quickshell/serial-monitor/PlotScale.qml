pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "build/qml/SerialMonitor"
import "ui"

RowLayout {
    id: root

    required property PlotGraph graph
    readonly property bool valid: low.valid && high.valid && Number(low.text) < Number(high.text)
    spacing: 4

    function apply(): void {
        if (!automatic.checked && valid)
            graph.setRange(Number(low.text), Number(high.text));
    }

    component Limit: Field {
        id: limit
        required property string label
        readonly property bool valid: /^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$/.test(text) && Number.isFinite(Number(text))
        readonly property bool invalid: !automatic.checked && !root.valid
        Layout.fillWidth: true
        Layout.minimumWidth: 32
        Layout.maximumWidth: 95
        implicitHeight: 28
        Accessible.name: label + " Y"
        placeholderText: bounds.compact ? label : ""
        font.family: Theme.mono
        font.pixelSize: 12
        leftPadding: 5
        rightPadding: 5
        hoverEnabled: true
        color: Theme.text
        background: Rectangle {
            color: Theme.canvas
            radius: 5
            border.color: limit.invalid ? Theme.red : limit.activeFocus ? Theme.accent : Theme.line
        }
        Hint {
            visible: limit.hovered || (limit.activeFocus && limit.invalid)
            text: limit.invalid ? "Enter numbers with Min < Max. Previous range retained." : limit.Accessible.name
        }
        onTextChanged: root.apply()
    }

    ActionButton {
        id: automatic
        objectName: "autoY"
        flat: true
        text: "Auto Y"
        hint: root.graph.yZoomed ? "Y zoom active · Double-click plot to restore scale" : "Fit visible signals"
        opacity: checked && root.graph.yZoomed ? 0.5 : 1
        horizontalPadding: 7
        checked: true
        checkable: true
        onToggled: {
            if (checked) {
                root.graph.autoRange();
            } else {
                const min = root.graph.minimum;
                const max = root.graph.maximum;
                low.text = String(min);
                high.text = String(max);
                root.apply();
            }
        }
    }
    RowLayout {
        id: bounds
        readonly property bool compact: root.width < 250
        visible: !automatic.checked
        Layout.leftMargin: compact ? 6 : 14
        Layout.fillWidth: true
        spacing: 5

        Text {
            visible: !bounds.compact
            text: "Min"
            color: Theme.secondary
            font.family: Theme.sans
            font.pixelSize: 12
        }
        Limit {
            id: low
            objectName: "plotMin"
            label: "Min"
        }
        Text {
            Layout.leftMargin: bounds.compact ? 0 : 8
            text: bounds.compact ? "…" : "Max"
            color: Theme.secondary
            font.family: Theme.sans
            font.pixelSize: 12
        }
        Limit {
            id: high
            objectName: "plotMax"
            label: "Max"
        }
    }
    Item {
        Layout.fillWidth: true
        Layout.preferredWidth: 0
    }
}
