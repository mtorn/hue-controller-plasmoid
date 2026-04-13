/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * EntertainmentPage.qml - List of entertainment areas.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "../components"
import "../../code/HueConversions.js" as HueConv

Item {
    id: entertainmentPage
    property var hueApi
    property var roomsModel

    function findRoomIndex(modelRef, roomId) {
        if (!modelRef) {
            return -1
        }

        for (var i = 0; i < modelRef.count; i++) {
            if (modelRef.get(i).id === roomId) {
                return i
            }
        }

        return -1
    }

    function setRoomProperties(roomId, changes) {
        var modelRefs = [entertainmentModel, roomsModel]
        for (var i = 0; i < modelRefs.length; i++) {
            var modelRef = modelRefs[i]
            var modelIndex = findRoomIndex(modelRef, roomId)
            if (modelIndex < 0) {
                continue
            }

            for (var key in changes) {
                if (changes.hasOwnProperty(key)) {
                    modelRef.setProperty(modelIndex, key, changes[key])
                }
            }
        }
    }

    function snapshotRoom(roomId, keys) {
        var modelIndex = findRoomIndex(entertainmentModel, roomId)
        var modelRef = entertainmentModel

        if (modelIndex < 0) {
            modelIndex = findRoomIndex(roomsModel, roomId)
            modelRef = roomsModel
        }

        if (modelIndex < 0 || !modelRef) {
            return null
        }

        var item = modelRef.get(modelIndex)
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
            visible: entertainmentListView.count === 0
            text: "No entertainment areas found.\nConfigure in the Hue app or check bridge connection."
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignCenter
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: 0.6
        }
        Item {
            id: entertainmentListWrapper
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                id: entertainmentListView
                anchors.fill: parent
                anchors.rightMargin: (entertainmentScrollBar.size < 1 ? (entertainmentScrollBar.implicitWidth + Kirigami.Units.smallSpacing) : 0)
                model: entertainmentModel
                spacing: Kirigami.Units.smallSpacing
                clip: true
                ScrollBar.vertical: ScrollBar {
                    id: entertainmentScrollBar
                    parent: entertainmentListView.parent
                    anchors.top: entertainmentListView.top
                    anchors.bottom: entertainmentListView.bottom
                    anchors.left: entertainmentListView.right
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    policy: ScrollBar.AsNeeded
                }

                delegate: RoomControl {
                    width: entertainmentListView.width

                    roomId: model.id || ""
                    roomName: model.name || "Unknown Area"
                    isOn: model.on || false
                    brightness: model.brightness || 0
                    lightCount: model.lightCount || 0
                    hueApi: entertainmentPage.hueApi
                    roomLights: model.lightIds ? String(model.lightIds).split(",").filter(Boolean) : []

                    onToggled: (newState) => {
                        var previousState = entertainmentPage.snapshotRoom(roomId, ["on"])
                        entertainmentPage.setRoomProperties(roomId, { "on": newState })
                        hueApi.putGroup(roomId, { "on": newState }, null, function() {
                            if (previousState) {
                                entertainmentPage.setRoomProperties(roomId, previousState)
                            }
                        })
                    }

                    onUserBrightnessChange: (newValue) => {
                        var briVal = HueConv.percentToBri(newValue)
                        var previousBrightness = entertainmentPage.snapshotRoom(roomId, ["brightness"])
                        entertainmentPage.setRoomProperties(roomId, { "brightness": newValue })
                        hueApi.putGroup(roomId, { "bri": briVal }, null, function() {
                            if (previousBrightness) {
                                entertainmentPage.setRoomProperties(roomId, previousBrightness)
                            }
                        })
                    }
                }
            }
        }
    }

    ListModel {
        id: entertainmentModel
        Component.onCompleted: updateModel()
    }

    function syncFilteredModel(targetModel, includeItem) {
        var desired = []
        if (roomsModel) {
            for (var i = 0; i < roomsModel.count; i++) {
                var item = roomsModel.get(i)
                if (includeItem(item)) {
                    desired.push(item)
                }
            }
        }

        for (var desiredIndex = 0; desiredIndex < desired.length; desiredIndex++) {
            var desiredItem = desired[desiredIndex]
            var currentIndex = findRoomIndex(targetModel, desiredItem.id)
            if (currentIndex < 0) {
                targetModel.insert(desiredIndex, desiredItem)
            } else {
                if (currentIndex !== desiredIndex) {
                    targetModel.move(currentIndex, desiredIndex, 1)
                }
                targetModel.set(desiredIndex, desiredItem)
            }
        }

        while (targetModel.count > desired.length) {
            targetModel.remove(targetModel.count - 1)
        }
    }

    function updateModel() {
        syncFilteredModel(entertainmentModel, function(item) {
            return item.type === "Entertainment"
        })
    }

    Connections {
        target: hueApi
        function onRoomsRefreshed() {
            updateModel()
        }
    }
}
