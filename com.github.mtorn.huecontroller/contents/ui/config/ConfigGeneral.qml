/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * ConfigGeneral.qml - Settings page for the standard Plasma config dialog.
 */

import QtQuick
import org.kde.kcmutils as KCM

import "../components"

KCM.SimpleKCM {
    property alias cfg_bridgeIp: settingsForm.bridgeIp
    property alias cfg_username: settingsForm.username
    property alias cfg_pollInterval: settingsForm.pollInterval

    BridgeSettingsForm {
        id: settingsForm
        width: parent ? parent.width : implicitWidth
        usernameReadOnly: true
        showClearUsernameButton: true
        footerText: "Bridge pairing and recovery are handled from the widget popup."

        onClearUsernameRequested: {
            username = ""
        }
    }
}
