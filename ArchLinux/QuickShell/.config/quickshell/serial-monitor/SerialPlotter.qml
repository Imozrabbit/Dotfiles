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
    readonly property double firstTick: Math.ceil(chart.firstSample)
    readonly property double lastTick: Math.floor(chart.lastSample)
    readonly property double sample: pointer.containsMouse && chart.width > 0 ? Math.max(firstTick, Math.min(lastTick, Math.round(chart.firstSample + (chart.lastSample - chart.firstSample) * pointer.mouseX / chart.width))) : lastTick
    property list<string> values
    // Retain small differences even when both limits have a large DC offset.
    readonly property int digits: Math.min(17, Math.max(6, 4 + Math.ceil(Math.log10(Math.max(Math.abs(chart.minimum), Math.abs(chart.maximum))) - Math.log10(chart.maximum - chart.minimum))))

    function tick(value: double): string {
        const rounded = Number(value.toPrecision(digits));
        return String(Number.isFinite(rounded) ? rounded : value);
    }

    function sampleX(index: double): double {
        const span = chart.lastSample - chart.firstSample;
        return span ? chart.width * (index - chart.firstSample) / span : chart.width / 2;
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
        function onPausedChanged(): void {
            // Resume may have no pending frame to refresh.
            if (!root.session.plot.paused)
                chart.resetView();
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
            color: pointer.containsMouse ? Theme.accent : Theme.secondary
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
            id: plotArea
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
                    width: plotArea.width
                    height: 1
                    y: Math.round(index * (plotArea.height - 1) / 4)
                    color: Theme.line
                }
            }
            Repeater {
                model: 3
                Tick {
                    required property int index
                    visible: plotArea.height > 90 && root.digits < 17
                    anchors.right: plotArea.left
                    anchors.rightMargin: 8
                    y: (index + 1) * plotArea.height / 4 - height / 2
                    text: root.tick(chart.maximum * ((3 - index) / 4) + chart.minimum * ((index + 1) / 4))
                }
            }
            Tick {
                visible: !root.small && root.firstTick !== root.lastTick
                anchors.top: parent.bottom
                anchors.topMargin: 3
                x: root.sampleX(root.firstTick)
                text: root.firstTick
            }
            Tick {
                visible: !root.small
                anchors.top: parent.bottom
                anchors.topMargin: 3
                x: Math.max(0, Math.min(parent.width - width, root.sampleX(root.lastTick) - (root.firstTick === root.lastTick ? width / 2 : width)))
                text: root.lastTick
            }
            PlotGraph {
                id: chart
                objectName: "plotGraph"
                anchors.fill: parent
                onChartChanged: root.values = valuesAt(root.sample)
                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.CrossCursor
                    property point previous

                    onWheel: wheel => {
                        if (width <= 0 || height <= 0)
                            return;
                        const vertical = (wheel.modifiers & Qt.ControlModifier) !== 0;
                        const anchor = vertical ? 1 - wheel.y / height : wheel.x / width;
                        const steps = wheel.angleDelta.y / 120 || wheel.pixelDelta.y / 60;
                        if (chart.zoom(anchor, steps, vertical))
                            root.session.plot.paused = true;
                    }
                    onPressed: mouse => previous = Qt.point(mouse.x, mouse.y)
                    onPositionChanged: mouse => {
                        if (!pressed || width <= 0 || height <= 0)
                            return;
                        chart.pan((mouse.x - previous.x) / width, (mouse.y - previous.y) / height);
                        previous = Qt.point(mouse.x, mouse.y);
                    }
                    onDoubleClicked: chart.resetView()
                }
                Rectangle {
                    visible: pointer.containsMouse
                    width: 1
                    height: parent.height
                    color: Theme.secondary
                    x: root.sampleX(root.sample)
                }
            }
        }
    }
}
