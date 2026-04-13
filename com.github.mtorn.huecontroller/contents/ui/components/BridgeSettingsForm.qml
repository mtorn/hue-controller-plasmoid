/*
 * SPDX-FileCopyrightText: 2026 mtorn <https://github.com/mtorn>
 * SPDX-License-Identifier: MIT
 *
 * BridgeSettingsForm.qml - Shared bridge settings fields for setup and config dialogs.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "../UiConstants.js" as UiConstants

Kirigami.FormLayout {
    id: form

    property alias bridgeIp: bridgeIpField.text
    property alias username: usernameField.text
    property alias pollInterval: pollIntervalSpinBox.value

    property bool showUsernameField: true
    property bool usernameReadOnly: false
    property bool showPollInterval: true
    property bool showClearUsernameButton: false

    property int pollIntervalFrom: UiConstants.pollIntervalMin
    property int pollIntervalTo: UiConstants.pollIntervalMax

    property string bridgeIpLabel: "Bridge IP Address:"
    property string usernameLabel: "API Username:"
    property string pollIntervalLabel: "Poll Interval (seconds):"
    property string bridgeIpPlaceholder: "e.g., 192.168.1.100"
    property string usernamePlaceholder: "Auto-generated during pairing"
    property string footerText: ""

    signal bridgeIpEdited(string bridgeIp)
    signal clearUsernameRequested()

    function syncBridgeIp(value) {
        if (!bridgeIpField.activeFocus) {
            bridgeIpField.text = value || ""
        }
    }

    function syncUsername(value) {
        if (!usernameField.activeFocus) {
            usernameField.text = value || ""
        }
    }

    function syncPollInterval(value) {
        if (value !== undefined && value !== null) {
            pollIntervalSpinBox.value = value
        }
    }

    TextField {
        id: bridgeIpField
        Kirigami.FormData.label: form.bridgeIpLabel
        placeholderText: form.bridgeIpPlaceholder

        onEditingFinished: {
            form.bridgeIpEdited(text.trim())
        }
    }

    TextField {
        id: usernameField
        visible: form.showUsernameField
        readOnly: form.usernameReadOnly
        Kirigami.FormData.label: form.usernameLabel
        placeholderText: form.usernamePlaceholder
    }

    SpinBox {
        id: pollIntervalSpinBox
        visible: form.showPollInterval
        Kirigami.FormData.label: form.pollIntervalLabel
        from: form.pollIntervalFrom
        to: form.pollIntervalTo
    }

    Button {
        visible: form.showClearUsernameButton && usernameField.text.length > 0
        text: "Clear API Username"
        icon.name: "edit-clear"

        onClicked: form.clearUsernameRequested()
    }

    Label {
        visible: form.footerText.length > 0
        text: form.footerText
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        font.italic: true
        opacity: 0.7
        color: Kirigami.Theme.neutralTextColor
    }
}
