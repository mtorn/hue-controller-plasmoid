/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * RoomsPage.qml - List of rooms and zones.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "../components"
import "../../code/HueConversions.js" as HueConv

Item {
    id: roomsPage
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
        var modelRefs = [roomsModelFilter, roomsModel]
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
        var modelIndex = findRoomIndex(roomsModelFilter, roomId)
        var modelRef = roomsModelFilter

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
            visible: roomsListView.count === 0
            text: "No rooms found.\nConfigure rooms in the Hue app."
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignCenter
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: 0.6
        }
        Item {
            id: roomsListWrapper
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                id: roomsListView
                anchors.fill: parent
                anchors.rightMargin: (roomsScrollBar.size < 1 ? (roomsScrollBar.implicitWidth + Kirigami.Units.smallSpacing) : 0)
                model: roomsModelFilter
                spacing: Kirigami.Units.smallSpacing
                clip: true
                ScrollBar.vertical: ScrollBar {
                    id: roomsScrollBar
                    parent: roomsListView.parent
                    anchors.top: roomsListView.top
                    anchors.bottom: roomsListView.bottom
                    anchors.left: roomsListView.right
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    policy: ScrollBar.AsNeeded
                }

                delegate: RoomControl {
                    width: roomsListView.width

                    roomId: model.id || ""
                    roomName: model.name || "Unknown Room"
                    isOn: model.on || false
                    brightness: model.brightness || 0
                    lightCount: model.lightCount || 0
                    hueApi: roomsPage.hueApi
                    roomLights: model.lightIds ? String(model.lightIds).split(",").filter(Boolean) : []

                    onToggled: (newState) => {
                        var previousState = roomsPage.snapshotRoom(roomId, ["on"])
                        roomsPage.setRoomProperties(roomId, { "on": newState })
                        hueApi.putGroup(roomId, { "on": newState }, null, function() {
                            if (previousState) {
                                roomsPage.setRoomProperties(roomId, previousState)
                            }
                        })
                    }

                    onUserBrightnessChange: (newValue) => {
                        // Bridge expects 0-254 brightness.
                        var briVal = HueConv.percentToBri(newValue)
                        var previousBrightness = roomsPage.snapshotRoom(roomId, ["brightness"])
                        roomsPage.setRoomProperties(roomId, { "brightness": newValue })
                        hueApi.putGroup(roomId, { "bri": briVal }, null, function() {
                            if (previousBrightness) {
                                roomsPage.setRoomProperties(roomId, previousBrightness)
                            }
                        })
                    }
                }
            }
        }
    }

    ListModel {
        id: roomsModelFilter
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
        syncFilteredModel(roomsModelFilter, function(item) {
            return item.type !== "Entertainment"
        })
    }

    Connections {
        target: hueApi
        function onRoomsRefreshed() {
            updateModel()
        }
    }
}
