import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: page
    property var hueApi
    property string mode: "off"
    property bool mediaGate: false
    property bool autostart: false
    property bool active: false

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            if (sourceName.indexOf("status") >= 0 && data.stdout) {
                try {
                    var s = JSON.parse(data.stdout)
                    page.mode = s.config.mode
                    page.mediaGate = s.config.media_gate
                    page.autostart = s.autostart === "enabled"
                    page.active = s.state ? s.state.active : false
                } catch (e) {}
            }
        }
        function run(cmd) { connectSource(cmd) }
    }
    function refresh() { exec.run("$HOME/.local/bin/hue-syncctl status") }
    Component.onCompleted: refresh()
    Timer { interval: 3000; running: true; repeat: true; onTriggered: page.refresh() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        PlasmaComponents.Label {
            text: "Desktop Sync"
            font.bold: true
        }
        PlasmaComponents.Label {
            text: page.active ? "Syncing now" : (page.mode === "off" ? "Off" : "Waiting (media gate)")
            opacity: 0.7
        }
        Repeater {
            model: [
                {label: "Screen / display sync", value: "screen"},
                {label: "Music sync", value: "music"},
                {label: "Cursor position sync", value: "cursor"},
                {label: "Off (restore lights)", value: "off"}
            ]
            PlasmaComponents.RadioButton {
                text: modelData.label
                checked: page.mode === modelData.value
                onClicked: { page.mode = modelData.value; exec.run("$HOME/.local/bin/hue-syncctl set mode " + modelData.value) }
            }
        }
        PlasmaComponents.CheckBox {
            text: "Only while media plays"
            checked: page.mediaGate
            onClicked: { page.mediaGate = checked; exec.run("$HOME/.local/bin/hue-syncctl set media_gate " + (checked ? "on" : "off")) }
        }
        PlasmaComponents.CheckBox {
            text: "Start syncing on login"
            checked: page.autostart
            onClicked: { page.autostart = checked; exec.run("$HOME/.local/bin/hue-syncctl set autostart " + (checked ? "on" : "off")) }
        }
        Item { Layout.fillHeight: true }
    }
}
