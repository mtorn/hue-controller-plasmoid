/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * PairingPage.qml - Bridge discovery and pairing.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "../components"

Item {
    id: pairingPage
    property var hueApi
    signal bridgeIpEdited(string bridgeIp)

    readonly property bool recoveryState: hueApi && (
        hueApi.status === "Auth Failed" ||
        hueApi.status === "Connection Failed" ||
        hueApi.status === "Discovery Failed"
    )

    function syncSettingsForm() {
        settingsForm.syncBridgeIp(hueApi ? hueApi.bridgeIp : "")
        settingsForm.syncUsername(hueApi ? hueApi.username : "")
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            text: "Hue Bridge Setup"
            font.bold: true
            Layout.fillWidth: true
        }

        BridgeSettingsForm {
            id: settingsForm
            Layout.fillWidth: true
            showPollInterval: false
            usernameReadOnly: true

            onBridgeIpEdited: (bridgeIp) => {
                pairingPage.bridgeIpEdited(bridgeIp)
            }
        }

        PlasmaComponents.Label {
            text: hueApi ? hueApi.status : "Disconnected"
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Button {
                text: "Discover Bridge"
                Layout.fillWidth: true
                onClicked: {
                    if (hueApi) hueApi.discoverBridge()
                }
            }

            PlasmaComponents.Button {
                text: recoveryState ? "Recover Bridge" : "Pair with Bridge"
                Layout.fillWidth: true
                enabled: hueApi && hueApi.bridgeIp && (recoveryState || !hueApi.username)
                onClicked: {
                    if (hueApi) hueApi.createUser("Hue Controller", "Plasma Widget")
                }
            }
        }

        PlasmaComponents.Label {
            text: {
                if (!hueApi) {
                    return ""
                }
                if (hueApi.status === "Connection Failed") {
                    return "Cannot reach bridge at " + (hueApi.bridgeIp || "(unset)") + ". Check the IP or rediscover the bridge."
                }
                if (hueApi.status === "Discovery Failed") {
                    return "Bridge discovery failed. Enter the bridge IP manually or try discovery again."
                }
                return "Saved authentication expired. Press the bridge link button and pair again."
            }
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: recoveryState
            color: Kirigami.Theme.negativeTextColor
        }

        PlasmaComponents.Label {
            text: "Press the link button on your Hue Bridge before pairing."
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: hueApi && (hueApi.status === "Press Link Button" || hueApi.status === "Auth Failed" || hueApi.status === "Connection Failed" || hueApi.status === "Discovery Failed")
            color: Kirigami.Theme.negativeTextColor
        }
    }

    Component.onCompleted: {
        syncSettingsForm()
    }

    onHueApiChanged: {
        syncSettingsForm()
    }

    Connections {
        target: hueApi
        function onBridgeIpChanged() {
            pairingPage.syncSettingsForm()
        }
        function onUsernameChanged() {
            pairingPage.syncSettingsForm()
        }
    }
}
