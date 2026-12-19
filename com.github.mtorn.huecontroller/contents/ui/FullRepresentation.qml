/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * FullRepresentation.qml - The expanded popup view.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "pages" as Pages

Item {
    id: fullRepresentation
    property var hueApi
    readonly property bool bridgeRecoveryRequired: hueApi && (
        hueApi.status === "Auth Failed" ||
        hueApi.status === "Connection Failed" ||
        hueApi.status === "Discovery Failed"
    )
    property bool bridgeConfigured: hueApi && hueApi.bridgeIp && hueApi.username && !bridgeRecoveryRequired
    signal bridgeIpEdited(string bridgeIp)

    function showErrorMessage(msg) {
        errorLabel.text = msg
        errorLabel.visible = true
        errorHideTimer.restart()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            visible: bridgeConfigured
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.TabBar {
                id: mainTabBar
                Layout.fillWidth: true

                PlasmaComponents.TabButton {
                    text: "Lights"
                }
                PlasmaComponents.TabButton {
                    text: "Rooms"
                }
                PlasmaComponents.TabButton {
                    text: "Ent."
                }
                PlasmaComponents.TabButton {
                    text: "Scenes"
                }
                PlasmaComponents.TabButton {
                    text: "Sync"
                }
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: !bridgeConfigured ? 0 : mainTabBar.currentIndex + 1

            Pages.PairingPage {
                visible: !bridgeConfigured
                hueApi: fullRepresentation.hueApi
                onBridgeIpEdited: (bridgeIp) => {
                    fullRepresentation.bridgeIpEdited(bridgeIp)
                }
            }

            Pages.LightsPage {
                hueApi: fullRepresentation.hueApi
                lightsModel: fullRepresentation.hueApi ? fullRepresentation.hueApi.lightsModel : null
            }

            Pages.RoomsPage {
                hueApi: fullRepresentation.hueApi
                roomsModel: fullRepresentation.hueApi ? fullRepresentation.hueApi.roomsModel : null
            }

            Pages.EntertainmentPage {
                hueApi: fullRepresentation.hueApi
                roomsModel: fullRepresentation.hueApi ? fullRepresentation.hueApi.roomsModel : null
            }

            Pages.ScenesPage {
                hueApi: fullRepresentation.hueApi
                scenesModel: fullRepresentation.hueApi ? fullRepresentation.hueApi.scenesModel : null
                roomsModel: fullRepresentation.hueApi ? fullRepresentation.hueApi.roomsModel : null
            }

            Pages.SyncPage {
                hueApi: fullRepresentation.hueApi
            }
        }

        PlasmaComponents.Label {
            id: errorLabel
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: false
            color: Kirigami.Theme.negativeTextColor
        }
    }

    Timer {
        id: errorHideTimer
        interval: 5000
        repeat: false
        onTriggered: errorLabel.visible = false
    }
}
