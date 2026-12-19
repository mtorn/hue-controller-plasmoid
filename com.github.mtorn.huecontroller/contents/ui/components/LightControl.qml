/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * LightControl.qml - Card for an individual light.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import Qt5Compat.GraphicalEffects  // For ColorOverlay on Qt6/Plasma 6

Item {
    id: lightControl
    property string lightName: "Light"
    property bool isOn: false
    property int brightness: 0
    property color currentColor: "#FFFF00"
    property int ct: 4000
    property bool supportsColor: false
    property bool supportsTemperature: false
    property bool showColorPicker: false

    signal toggled(bool on)
    signal userBrightnessChange(int value)
    signal colorChanged(color newColor)
    signal temperatureChanged(int kelvin)

    implicitHeight: contentLayout.implicitHeight + Kirigami.Units.smallSpacing * 2

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.smallSpacing
        color: Kirigami.Theme.backgroundColor
        border.color: Kirigami.Theme.disabledTextColor
        border.width: 1
        opacity: 0.3
    }

    ColumnLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Item {
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium

                Kirigami.Icon {
                    id: lightIcon
                    anchors.fill: parent
                    source: Qt.resolvedUrl("lightbulb-symbolic.svg")
                }

                ColorOverlay {
                    anchors.fill: lightIcon
                    source: lightIcon
                    color: lightControl.isOn ? lightControl.currentColor : Kirigami.Theme.disabledTextColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                PlasmaComponents.Label {
                    text: lightControl.lightName
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

            PlasmaComponents.Switch {
                checked: lightControl.isOn
                onCheckedChanged: {
                    if (checked !== lightControl.isOn) {
                        lightControl.toggled(checked)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: lightControl.isOn

            BrightnessSlider {
                Layout.fillWidth: true
                value: lightControl.brightness
                onEditingFinished: (val) => {
                    if (val !== lightControl.brightness) {
                        lightControl.userBrightnessChange(val)
                    }
                }
            }

            PlasmaComponents.ToolButton {
                icon.name: "color-picker"
                visible: lightControl.supportsColor || lightControl.supportsTemperature
                checkable: true
                checked: lightControl.showColorPicker
                onClicked: lightControl.showColorPicker = !lightControl.showColorPicker
            }
        }

        ColorPicker {
            Layout.fillWidth: true
            visible: lightControl.isOn && lightControl.showColorPicker && (supportsColor || supportsTemperature)
            supportsColor: lightControl.supportsColor
            supportsTemperature: lightControl.supportsTemperature
            selectedColor: lightControl.currentColor
            colorTemperature: lightControl.ct

            onColorSelected: (newColor) => {
                lightControl.colorChanged(newColor)
            }

            onTemperatureSelected: (kelvin) => {
                lightControl.temperatureChanged(kelvin)
            }
        }
    }
}
