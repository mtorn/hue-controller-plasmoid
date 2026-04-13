/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * LightsPage.qml - List of individual lights.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "../components"
import "../../code/HueConversions.js" as HueConv

Item {
    id: lightsPage
    property var hueApi
    property var lightsModel

    function findLightIndex(lightId) {
        if (!lightsModel) {
            return -1
        }

        for (var i = 0; i < lightsModel.count; i++) {
            if (lightsModel.get(i).id === lightId) {
                return i
            }
        }

        return -1
    }

    function setLightProperties(lightId, changes) {
        var modelIndex = findLightIndex(lightId)
        if (modelIndex < 0) {
            return
        }

        for (var key in changes) {
            if (changes.hasOwnProperty(key)) {
                lightsModel.setProperty(modelIndex, key, changes[key])
            }
        }
    }

    function snapshotLight(lightId, keys) {
        var modelIndex = findLightIndex(lightId)
        if (modelIndex < 0) {
            return null
        }

        var item = lightsModel.get(modelIndex)
        var snapshot = {}
        for (var i = 0; i < keys.length; i++) {
            snapshot[keys[i]] = item[keys[i]]
        }

        return snapshot
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            visible: lightsListView.count === 0
            text: "No lights found."
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignCenter
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: 0.6
        }

        Item {
            id: lightsListWrapper
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: lightsListView
                anchors.fill: parent
                anchors.rightMargin: (lightsScrollBar.size < 1 ? (lightsScrollBar.implicitWidth + Kirigami.Units.smallSpacing) : 0)
                model: lightsModel
                spacing: Kirigami.Units.smallSpacing
                clip: true

                ScrollBar.vertical: ScrollBar {
                    id: lightsScrollBar
                    parent: lightsListView.parent
                    anchors.top: lightsListView.top
                    anchors.bottom: lightsListView.bottom
                    anchors.left: lightsListView.right
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    policy: ScrollBar.AsNeeded
                }

                delegate: LightControl {
                    width: lightsListView.width

                    lightName: model.name || "Unknown Light"
                    isOn: model.on || false
                    brightness: model.brightness || 0
                    currentColor: model.color || "#FFFF00"
                    ct: model.ct && model.ct > 0 ? Math.round(1000000 / model.ct) : 4000
                    supportsColor: model.supportsColor === true
                    supportsTemperature: model.supportsTemperature === true

                    onToggled: (newState) => {
                        var targetLightId = model.id || ""
                        var previousState = lightsPage.snapshotLight(targetLightId, ["on"])
                        lightsPage.setLightProperties(targetLightId, { "on": newState })
                        hueApi.putLight(targetLightId, { "on": newState }, null, function() {
                            if (previousState) {
                                lightsPage.setLightProperties(targetLightId, previousState)
                            }
                        })
                    }

                    onUserBrightnessChange: (newValue) => {
                        var targetLightId = model.id || ""
                        var previousBrightness = lightsPage.snapshotLight(targetLightId, ["brightness"])
                        lightsPage.setLightProperties(targetLightId, { "brightness": newValue })
                        hueApi.putLight(targetLightId, { "dimming": { "brightness": newValue } }, null, function() {
                            if (previousBrightness) {
                                lightsPage.setLightProperties(targetLightId, previousBrightness)
                            }
                        })
                    }

                    onColorChanged: (newColor) => {
                        var targetLightId = model.id || ""
                        var previousColor = lightsPage.snapshotLight(targetLightId, ["color", "hue", "sat", "colorMode"])
                        var rawHue = newColor.hsvHue
                        var hue = (isNaN(rawHue) || rawHue < 0) ? 0 : rawHue
                        var sat = newColor.hsvSaturation
                        var cStr = String(newColor).toUpperCase()
                        if (cStr.length === 9) cStr = "#" + cStr.substring(3)
                        lightsPage.setLightProperties(targetLightId, {
                            "color": cStr,
                            "hue": hue,
                            "sat": sat,
                            "colorMode": "hs"
                        })
                        hueApi.setLightColor(targetLightId, hue, sat, null, function() {
                            if (previousColor) {
                                lightsPage.setLightProperties(targetLightId, previousColor)
                            }
                        })
                    }

                    onTemperatureChanged: (kelvin) => {
                        var targetLightId = model.id || ""
                        var previousTemperature = lightsPage.snapshotLight(targetLightId, ["ct", "color", "colorMode"])
                        var mired = Math.round(1000000 / kelvin)
                        var cStr = String(HueConv.ctToRgb(mired)).toUpperCase()
                        if (cStr.length === 9) cStr = "#" + cStr.substring(3)
                        lightsPage.setLightProperties(targetLightId, {
                            "ct": mired,
                            "color": cStr,
                            "colorMode": "ct"
                        })
                        hueApi.setLightTemperature(targetLightId, kelvin, null, function() {
                            if (previousTemperature) {
                                lightsPage.setLightProperties(targetLightId, previousTemperature)
                            }
                        })
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        if (hueApi) hueApi.refreshData()
    }
}
