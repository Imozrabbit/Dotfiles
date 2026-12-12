pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "build/qml/SerialMonitor"
import "ui"

ColumnLayout {
    id: root

    required property SerialSession session
    readonly property alias graph: chart
    readonly property bool small: height < 145
    readonly property double sample: hover.hovered && chart.width > 0 ? Math.round(chart.firstSample + (chart.lastSample - chart.firstSample) * Math.max(0, Math.min(1, hover.point.position.x / chart.width))) : chart.lastSample
    property list<string> values
    // Retain small differences even when both limits have a large DC offset.
    readonly property int digits: Math.min(17, Math.max(6, 4 + Math.ceil(Math.log10(Math.max(Math.abs(chart.minimum), Math.abs(chart.maximum))) - Math.log10(chart.maximum - chart.minimum))))

    function tick(value: double): string {
        const rounded = Number(value.toPrecision(digits));
        return String(Number.isFinite(rounded) ? rounded : value);
    }

    spacing: 0
    clip: true
    onSampleChanged: values = chart.valuesAt(sample)

    Binding {
        target: root.session.plot
        property: "active"
        value: root.visible && root.Window.visibility !== Window.Minimized && root.Window.visibility !== Window.Hidden
    }
    Connections {
        target: root.session.plot
        function onFrameChanged(): void {
            chart.refresh(root.session.plot);
        }
    }

    component Tick: Text {
        font.family: Theme.mono
        font.pixelSize: 11
        color: Theme.secondary
        textFormat: Text.PlainText
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.preferredHeight: root.small ? 28 : 38
        Layout.maximumHeight: Layout.preferredHeight
        spacing: 8
        visible: root.session.plot.labels.length > 0 || root.session.plot.errorString !== ""

        Flickable {
            id: legend
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: entries.width
            contentHeight: height
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.horizontal: ScrollBar {
                policy: legend.contentWidth > legend.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                height: 5
                padding: 0
            }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse
                onWheel: event => {
                    legend.contentX = Math.max(0, Math.min(legend.contentWidth - legend.width, legend.contentX - event.angleDelta.y));
                }
            }
            Row {
                id: entries
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                Repeater {
                    model: root.session.plot.labels
                    CheckBox {
                        id: signalBox
                        required property int index
                        required property string modelData
                        readonly property color ink: chart.channelColor(index)
                        objectName: "signal" + index
                        padding: 0
                        spacing: 5
                        checked: chart.channelShown(index)
                        text: modelData + ": " + (root.values[index] ?? "—")
                        onToggled: chart.showChannel(index, checked)
                        onActiveFocusChanged: {
                            if (activeFocus)
                                legend.contentX = Math.max(0, Math.min(x, legend.contentWidth - legend.width));
                        }
                        indicator: Rectangle {
                            implicitWidth: 12
                            implicitHeight: 12
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: signalBox.checked ? signalBox.ink : "transparent"
                            border.color: signalBox.visualFocus ? Theme.text : signalBox.ink
                        }
                        contentItem: Tick {
                            leftPadding: signalBox.indicator.width + signalBox.spacing
                            text: signalBox.text
                            font.pixelSize: 12
                            color: signalBox.checked ? signalBox.ink : Theme.muted
                            font.strikeout: !signalBox.checked
                        }
                    }
                }
            }
        }

        Tick {
            id: warning
            objectName: "plotWarning"
            visible: root.session.plot.errorString !== ""
            text: "32-signal limit"
            color: Theme.amber
            Accessible.name: root.session.plot.errorString
            activeFocusOnTab: true
            HoverHandler {
                id: warningHover
            }
            Hint {
                visible: warningHover.hovered || warning.activeFocus
                text: root.session.plot.errorString
            }
        }
        Tick {
            visible: chart.lastSample > 0
            text: "Sample " + root.sample
            color: hover.hovered ? Theme.accent : Theme.secondary
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 0
        Layout.leftMargin: 8
        Layout.rightMargin: 12
        Layout.topMargin: root.small ? 5 : 9
        Layout.bottomMargin: root.small ? 8 : 24

        Tick {
            anchors.centerIn: parent
            visible: !chart.lastSample
            font.pixelSize: 13
            text: root.session.plot.labels.length ? "No visible samples" : root.session.plot.paused ? "Plot paused" : root.session.connected ? "Waiting for numeric samples" : "Waiting for connection"
        }

        Item {
            anchors.fill: parent
            anchors.leftMargin: Math.max(44, topTick.implicitWidth, bottomTick.implicitWidth) + 8
            visible: chart.lastSample > 0

            Tick {
                id: topTick
                objectName: "plotTop"
                anchors.right: parent.left
                anchors.rightMargin: 8
                y: -height / 2
                text: root.tick(chart.maximum)
            }
            Tick {
                id: bottomTick
                objectName: "plotBottom"
                anchors.right: parent.left
                anchors.rightMargin: 8
                y: parent.height - height / 2
                text: root.tick(chart.minimum)
            }
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    width: parent.width
                    height: 1
                    y: Math.round(index * (parent.height - 1) / 4)
                    color: Theme.line
                }
            }
            Repeater {
                model: 3
                Tick {
                    required property int index
                    visible: parent.height > 90 && root.digits < 17
                    anchors.right: parent.left
                    anchors.rightMargin: 8
                    y: (index + 1) * parent.height / 4 - height / 2
                    text: root.tick(chart.maximum * ((3 - index) / 4) + chart.minimum * ((index + 1) / 4))
                }
            }
            Tick {
                visible: !root.small && chart.firstSample !== chart.lastSample
                anchors.top: parent.bottom
                anchors.topMargin: 3
                text: chart.firstSample
            }
            Tick {
                visible: !root.small
                anchors.top: parent.bottom
                anchors.topMargin: 3
                x: chart.firstSample === chart.lastSample ? (parent.width - width) / 2 : parent.width - width
                text: chart.lastSample
            }
            PlotGraph {
                id: chart
                objectName: "plotGraph"
                anchors.fill: parent
                onChartChanged: root.values = valuesAt(root.sample)
                HoverHandler {
                    id: hover
                    cursorShape: Qt.CrossCursor
                }
                Rectangle {
                    visible: hover.hovered
                    width: 1
                    height: parent.height
                    color: Theme.secondary
                    x: chart.firstSample === chart.lastSample ? chart.width / 2 : chart.width * (root.sample - chart.firstSample) / (chart.lastSample - chart.firstSample)
                }
            }
        }
    }
}
