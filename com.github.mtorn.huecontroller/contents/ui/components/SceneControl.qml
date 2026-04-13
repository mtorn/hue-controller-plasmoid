/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * SceneControl.qml - Card for a scene with an apply button.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: sceneControl
    property string sceneId: ""
    property string sceneName: "Scene"
    property string groupId: "0"
    property var sceneLights: []
    signal applyScene(string targetGroupId, string targetSceneId)

    implicitHeight: contentLayout.implicitHeight + Kirigami.Units.smallSpacing * 2

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.smallSpacing
        color: Kirigami.Theme.backgroundColor
        border.color: Kirigami.Theme.disabledTextColor
        border.width: 1
        opacity: 0.3
    }

    RowLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            source: "view-pim-tasks"
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            PlasmaComponents.Label {
                text: sceneControl.sceneName
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.bold: true
            }

            PlasmaComponents.Label {
                text: (sceneLights ? sceneLights.length : 0) + " lights"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                opacity: 0.7
            }
        }

        PlasmaComponents.Button {
            text: "Apply"
            icon.name: "media-playback-start"
            onClicked: {
                sceneControl.applyScene(sceneControl.groupId, sceneControl.sceneId)
            }
        }
    }
}
