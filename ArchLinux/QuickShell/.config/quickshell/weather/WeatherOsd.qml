pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import QtQuick.Layouts

Variants {
    model: Quickshell.screens.filter(s => s.name === "HDMI-A-1")

    PanelWindow {
        property var modelData
        screen: modelData

        WlrLayershell.namespace: "weather"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}

        anchors {
            top: true
            right: true
        }
        margins {
            top: 57
            right: 22 // Match the clock date's right edge and desktop-status.
        }

        implicitWidth: 260
        implicitHeight: 40
        color: "transparent"
        surfaceFormat.opaque: false

        WeatherService {
            id: wx
        }

        RowLayout {
            anchors.centerIn: parent
            width: parent.width
            height: 35
            spacing: 0

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: isNaN(wx.nowTempC) ? "--" : Math.round(wx.nowTempC) + "°"
                color: "#e6e1e1e2"
                font.family: "BigBlueTermPlus Nerd Font"
                font.pixelSize: 22
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: wx.conditionIcon + "   "
                color: "#e6e1e1e2"
                font.pixelSize: 22
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: isNaN(wx.minTempC) ? "--" : Math.round(wx.minTempC) + "°"
                color: "#e6e1e1e2"
                font.family: "BigBlueTermPlus Nerd Font"
                font.pixelSize: 22
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                implicitWidth: 100
                implicitHeight: 5
                radius: 6
                color: "#2c2c2e80"

                readonly property real fillFraction: {
                    const min = wx.minTempC;
                    const range = wx.maxTempC - min;
                    if (!Number.isFinite(range) || range <= 0 || !Number.isFinite(wx.nowTempC))
                        return 0;
                    return Math.max(0, Math.min(1, (wx.nowTempC - min) / range));
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    height: parent.height
                    radius: parent.radius
                    color: "#e6e1e1e2"
                    width: parent.width * parent.fillFraction
                }
            }

            Text {
                id: maxTemperature
                Layout.alignment: Qt.AlignVCenter
                text: " " + (isNaN(wx.maxTempC) ? "--" : Math.round(wx.maxTempC) + "°")
                color: "#e6e1e1e2"
                font.family: "BigBlueTermPlus Nerd Font"
                font.pixelSize: 22
                // Align painted glyphs, not the degree sign's trailing cell.
                rightPadding: Math.min(0, maxTemperatureInk.tightBoundingRect.x + maxTemperatureInk.tightBoundingRect.width - Math.ceil(maxTemperatureInk.advanceWidth))
                TextMetrics {
                    id: maxTemperatureInk
                    font: maxTemperature.font
                    text: maxTemperature.text
                }
            }
        }
    }
}
