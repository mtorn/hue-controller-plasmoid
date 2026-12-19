/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * ScenesPage.qml - List of scenes with apply controls.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "../components"

Item {
    id: scenesPage
    property var hueApi
    property var scenesModel
    property var roomsModel

    function findSceneIndex(modelRef, sceneId) {
        if (!modelRef) {
            return -1
        }

        for (var i = 0; i < modelRef.count; i++) {
            if (modelRef.get(i).sceneId === sceneId) {
                return i
            }
        }

        return -1
    }

    function findRoomFilterIndex(groupId) {
        if (!roomFilterModel) {
            return -1
        }

        for (var i = 0; i < roomFilterModel.count; i++) {
            if (roomFilterModel.get(i).id === groupId) {
                return i
            }
        }

        return -1
    }

    function hasRoomSelection() {
        return roomFilterBox.currentIndex > 0 && roomFilterBox.currentIndex < roomFilterModel.count
    }

    function currentFilterGroupId() {
        if (!hasRoomSelection()) {
            return ""
        }

        return roomFilterModel.get(roomFilterBox.currentIndex).id
    }

    function syncRoomFilterModel() {
        var previousGroupId = currentFilterGroupId()
        var desired = [{
            "id": "",
            "name": "Select room or area"
        }]

        if (roomsModel) {
            for (var i = 0; i < roomsModel.count; i++) {
                var room = roomsModel.get(i)
                desired.push({
                    "id": room.id || "",
                    "name": room.name || "Unnamed Room"
                })
            }
        }

        for (var desiredIndex = 0; desiredIndex < desired.length; desiredIndex++) {
            var desiredItem = desired[desiredIndex]
            if (desiredIndex < roomFilterModel.count) {
                roomFilterModel.set(desiredIndex, desiredItem)
            } else {
                roomFilterModel.append(desiredItem)
            }
        }

        while (roomFilterModel.count > desired.length) {
            roomFilterModel.remove(roomFilterModel.count - 1)
        }

        var nextIndex = previousGroupId ? findRoomFilterIndex(previousGroupId) : 0
        roomFilterBox.currentIndex = nextIndex >= 0 ? nextIndex : 0
    }

    function syncFilteredScenes() {
        var desired = []
        var filterGroupId = currentFilterGroupId()

        if (scenesModel && filterGroupId !== "") {
            for (var i = 0; i < scenesModel.count; i++) {
                var scene = scenesModel.get(i)
                if (scene.groupId === filterGroupId) {
                    desired.push({
                        "sceneId": scene.sceneId,
                        "name": scene.name,
                        "groupId": scene.groupId,
                        "lightIds": scene.lightIds
                    })
                }
            }
        }

        for (var desiredIndex = 0; desiredIndex < desired.length; desiredIndex++) {
            var desiredItem = desired[desiredIndex]
            var currentIndex = findSceneIndex(filteredScenesModel, desiredItem.sceneId)
            if (currentIndex < 0) {
                filteredScenesModel.insert(desiredIndex, desiredItem)
            } else {
                if (currentIndex !== desiredIndex) {
                    filteredScenesModel.move(currentIndex, desiredIndex, 1)
                }
                filteredScenesModel.set(desiredIndex, desiredItem)
            }
        }

        while (filteredScenesModel.count > desired.length) {
            filteredScenesModel.remove(filteredScenesModel.count - 1)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing

        PlasmaComponents.ComboBox {
            id: roomFilterBox
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            implicitWidth: Kirigami.Units.gridUnit * 10
            model: roomFilterModel
            textRole: "name"
            visible: roomFilterModel.count > 1
            onCurrentIndexChanged: {
                scenesPage.syncFilteredScenes()
            }
        }

        PlasmaComponents.Label {
            visible: scenesListView.count === 0
            text: {
                if (!roomsModel || roomsModel.count === 0) {
                    return "No rooms found.\nConfigure rooms in the Hue app."
                }

                if (!hasRoomSelection()) {
                    return "Select a room or area to view scenes."
                }

                if (scenesModel && scenesModel.count > 0) {
                    return "No scenes found for this room."
                }

                return "No scenes found.\nCreate scenes in the Hue app."
            }
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignCenter
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: 0.6
        }

        Item {
            id: scenesListWrapper
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: scenesListView
                anchors.fill: parent
                anchors.rightMargin: (scenesScrollBar.size < 1 ? (scenesScrollBar.implicitWidth + Kirigami.Units.smallSpacing) : 0)
                model: filteredScenesModel
                spacing: Kirigami.Units.smallSpacing
                clip: true

                ScrollBar.vertical: ScrollBar {
                    id: scenesScrollBar
                    parent: scenesListView.parent
                    anchors.top: scenesListView.top
                    anchors.bottom: scenesListView.bottom
                    anchors.left: scenesListView.right
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    policy: ScrollBar.AsNeeded
                }

                delegate: SceneControl {
                    width: scenesListView.width

                    sceneId: model.sceneId || ""
                    sceneName: model.name || "Unknown Scene"
                    groupId: model.groupId || "0"
                    sceneLights: model.lightIds ? String(model.lightIds).split(",").filter(Boolean) : []

                    onApplyScene: (groupId, sceneId) => {
                        hueApi.recallScene(groupId, sceneId)
                    }
                }
            }
        }
    }

    ListModel {
        id: roomFilterModel
    }

    ListModel {
        id: filteredScenesModel
        Component.onCompleted: {
            scenesPage.syncRoomFilterModel()
            scenesPage.syncFilteredScenes()
        }
    }

    Connections {
        target: hueApi
        function onScenesRefreshed() {
            scenesPage.syncFilteredScenes()
        }
        function onRoomsRefreshed() {
            scenesPage.syncRoomFilterModel()
            scenesPage.syncFilteredScenes()
        }
    }
}
