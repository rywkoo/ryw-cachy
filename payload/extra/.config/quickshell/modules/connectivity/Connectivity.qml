import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../theme" as SharedTheme

PanelWindow {
    id: root

    visible: false
    color: "transparent"
    exclusiveZone: 0
    implicitWidth: 710
    implicitHeight: root.drawerHeight

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: 8
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "connectivity"
    WlrLayershell.keyboardFocus: root.panelOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property bool panelOpen: false
    property bool wifiEnabled: false
    property bool ethernetConnected: false
    property bool confirmingEthernetDisconnect: false
    property string ethernetName: ""
    property string ethernetDevice: ""
    property string activeConnectionName: ""
    property string activeConnectionDevice: ""
    property string dnsMode: "auto"
    property string dnsIpv4Primary: ""
    property string dnsIpv4Alternative: ""
    property string dnsIpv6Primary: ""
    property string dnsIpv6Alternative: ""
    property bool dnsTouched: false
    property string connectedWifi: "Not connected"
    property var wifiNetworks: []
    property string selectedSSID: ""
    property string selectedSecurity: ""
    property string password: ""
    property string statusText: ""
    property bool connecting: false

    // Bluetooth state is now hosted by this combined panel so both columns
    // share one drawer, one focus surface, and one animation timeline.
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool bluetoothEnabled: adapter ? adapter.enabled : false
    readonly property var bluetoothDevices: adapter ? adapter.devices.values : []
    readonly property var namedDevices: bluetoothDevices.filter(function(device) {
        if (!device || !device.name)
            return false
        var deviceName = String(device.name).trim()
        if (deviceName.length === 0 || deviceName === String(device.address || ""))
            return false
        return !/^[0-9:._-]+$/.test(deviceName)
    })
    readonly property bool scanning: adapter ? adapter.discovering : false
    readonly property bool dnsEnabled: root.dnsMode === "custom"
    // One eased value drives the drawer, both cards, and DNS editor together.
    // This avoids competing height animations and the previous squeeze/bounce.
    property real dnsExpansion: 0.0
    readonly property real drawerHeight: 350 + (125 * root.dnsExpansion)
    readonly property real cardHeight: 289 + (121 * root.dnsExpansion)

    Behavior on dnsExpansion {
        NumberAnimation {
            duration: 240
            easing.type: Easing.InOutCubic
        }
    }

    // Match AudioMixer.qml: deep shared surfaces, ice text, and a subtle
    // color6 (cyan) outline. Controls use the same lighter deep surface.
    readonly property color panelColor: SharedTheme.Theme.deep
    readonly property color cardColor: SharedTheme.Theme.deep
    readonly property color contentColor: Qt.lighter(panelColor, 1.14)
    readonly property color selectorColor: Qt.lighter(panelColor, 1.14)
    readonly property color selectorHoverColor: Qt.lighter(panelColor, 1.24)
    readonly property color textColor: SharedTheme.Theme.ice
    readonly property color textMuted: Qt.darker(textColor, 1.22)
    readonly property color innerBorder: Qt.rgba(
        SharedTheme.Theme.cyan.r,
        SharedTheme.Theme.cyan.g,
        SharedTheme.Theme.cyan.b,
        0.30
    )
    readonly property color accentColor: SharedTheme.Theme.red
    // Solid Pywal color6 controls, matching the AudioMixer palette.
    readonly property color solidButtonColor: SharedTheme.Theme.cyan
    readonly property color solidButtonHoverColor: Qt.lighter(solidButtonColor, 1.08)
    readonly property color solidButtonPressedColor: Qt.darker(solidButtonColor, 1.08)
    readonly property color solidButtonTextColor: SharedTheme.Theme.deep
    // DNS fields stay within the color6 palette, just slightly darker than the pills.
    readonly property color dnsFieldColor: Qt.darker(solidButtonColor, 1.12)
    readonly property color dnsFieldTextColor: SharedTheme.Theme.deep
    readonly property color dnsFieldPlaceholderColor: Qt.rgba(
        SharedTheme.Theme.deep.r,
        SharedTheme.Theme.deep.g,
        SharedTheme.Theme.deep.b,
        0.66
    )
    // DNS inputs use a visible color6 stroke, matching the other panel controls.
    readonly property color dnsFieldBorderColor: root.innerBorder
    readonly property string uiFont: SharedTheme.Theme.font

    function openPanel() {
        closeTimer.stop()
        visible = true
        panelOpen = true
        refreshAll()
    }

    function closePanel() {
        if (!visible || !panelOpen)
            return
        panelOpen = false
        closeTimer.restart()
    }

    function togglePanel() {
        if (panelOpen)
            closePanel()
        else
            openPanel()
    }

    function setBluetoothPower(enabled) {
        if (adapter)
            adapter.enabled = enabled
    }

    function toggleBluetoothDevice(device, connected) {
        if (connected)
            device.disconnect()
        else if (device.paired)
            device.connect()
        else
            device.pair()
    }

    function toggleBluetoothScan() {
        if (adapter && adapter.enabled)
            adapter.discovering = !adapter.discovering
    }

    function splitNmcliLine(line) {
        let fields = []
        let field = ""
        let escaped = false
        for (let i = 0; i < line.length; i++) {
            const ch = line[i]
            if (escaped) {
                field += ch
                escaped = false
            } else if (ch === "\\") {
                escaped = true
            } else if (ch === ":") {
                fields.push(field)
                field = ""
            } else {
                field += ch
            }
        }
        if (escaped)
            field += "\\"
        fields.push(field)
        return fields
    }

    function refreshAll() {
        ethernetProcess.command = [
            "nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"
        ]
        ethernetProcess.running = true

        wifiStatusProcess.command = ["nmcli", "radio", "wifi"]
        wifiStatusProcess.running = true

        wifiConnectionProcess.command = [
            "nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show", "--active"
        ]
        wifiConnectionProcess.running = true


        refreshNetworks()
    }

    function refreshNetworks() {
        if (!wifiEnabled)
            return
        wifiListProcess.command = [
            "nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY",
            "device", "wifi", "list", "--rescan", "yes"
        ]
        wifiListProcess.running = true
    }

    function connectWifi(ssid, security, pass) {
        if (!ssid)
            return
        let command = ["nmcli", "--wait", "30", "device", "wifi", "connect", ssid]
        if (security && security !== "--") {
            if (!pass) {
                selectedSSID = ssid
                selectedSecurity = security
                password = ""
                passwordDialog.open()
                return
            }
            command.push("password", pass)
        }
        connecting = true
        statusText = "Connecting to " + ssid + "…"
        wifiActionProcess.command = command
        wifiActionProcess.running = true
    }

    function setWifiPower(enabled) {
        wifiActionProcess.command = ["nmcli", "radio", "wifi", enabled ? "on" : "off"]
        wifiActionProcess.running = true
    }

    function connectEthernet() {
        if (ethernetConnected)
            return
        if (!ethernetDevice) {
            statusText = "No Ethernet interface found"
            refreshAll()
            return
        }
        statusText = "Connecting Ethernet…"
        ethernetActionProcess.command = ["nmcli", "device", "connect", ethernetDevice]
        ethernetActionProcess.running = true
    }

    function disconnectEthernet() {
        if (!ethernetConnected || !ethernetDevice)
            return
        confirmingEthernetDisconnect = false
        ethernetActionProcess.command = ["nmcli", "device", "disconnect", ethernetDevice]
        ethernetActionProcess.running = true
        statusText = "Disconnecting Ethernet…"
    }

    function applyDnsSettings() {
        if (!activeConnectionName || !dnsTouched)
            return
        const ipv4 = [dnsIpv4Primary.trim(), dnsIpv4Alternative.trim()]
            .filter(value => value.length > 0).join(",")
        const ipv6 = [dnsIpv6Primary.trim(), dnsIpv6Alternative.trim()]
            .filter(value => value.length > 0).join(",")
        dnsActionProcess.command = [
            "nmcli", "connection", "modify", activeConnectionName,
            "ipv4.ignore-auto-dns", "yes", "ipv4.dns", ipv4,
            "ipv6.ignore-auto-dns", "yes", "ipv6.dns", ipv6
        ]
        dnsActionProcess.running = true
        statusText = "Applying custom DNS…"
    }

    function setDnsMode(mode) {
        dnsMode = mode
        dnsExpansion = mode === "custom" ? 1.0 : 0.0
        if (mode === "auto") {
            dnsTouched = false
            if (activeConnectionName) {
                dnsActionProcess.command = [
                    "nmcli", "connection", "modify", activeConnectionName,
                    "ipv4.ignore-auto-dns", "no", "ipv4.dns", "",
                    "ipv6.ignore-auto-dns", "no", "ipv6.dns", ""
                ]
                dnsActionProcess.running = true
                statusText = "Restoring automatic DNS…"
            }
        } else {
            dnsTouched = false
        }
    }


    Timer {
        id: closeTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!root.panelOpen)
                root.visible = false
        }
    }

    // Both existing shortcut names now open the same combined drawer.
    GlobalShortcut {
        name: "connectivity-toggle"
        description: "Toggle Network and Bluetooth panel"
        onPressed: root.togglePanel()
    }

    GlobalShortcut {
        name: "bluetooth-toggle"
        description: "Toggle Network and Bluetooth panel"
        onPressed: root.togglePanel()
    }

    IpcHandler {
        target: "connectivity"
        function toggle(): void { root.togglePanel() }
        function open(): void { root.openPanel() }
        function close(): void { root.closePanel() }
    }

    IpcHandler {
        target: "bluetooth"
        function toggle(): void { root.togglePanel() }
        function open(): void { root.openPanel() }
        function close(): void { root.closePanel() }
    }

    Item {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.panelOpen ? 710 : 0
        height: root.drawerHeight
        opacity: root.panelOpen ? 1 : 0
        scale: root.panelOpen ? 1 : 0.96
        clip: true
        focus: root.panelOpen

        // Match the latest AudioMixer drawer: 220ms expansion/scale and 160ms fade.
        Behavior on width {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        // Height follows the shared dnsExpansion animation directly.
        Behavior on opacity {
            NumberAnimation { duration: 160 }
        }
        Behavior on scale {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        Keys.onEscapePressed: root.closePanel()

        Rectangle {
            anchors.fill: parent
            radius: 22
            color: root.panelColor
        }

        Text {
            x: 18
            y: 15
            text: "Network & Bluetooth"
            color: SharedTheme.Theme.ice
            font.family: root.uiFont
            font.pixelSize: 15
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
        }

        Rectangle {
            id: closeButton
            width: 32
            height: 32
            radius: 16
            x: panel.width - width - 14
            y: 9
            color: closeMouse.containsMouse ? root.selectorHoverColor : root.selectorColor

            Text {
                anchors.centerIn: parent
                text: "×"
                color: SharedTheme.Theme.ice
                font.family: root.uiFont
                font.pixelSize: 19
                font.weight: Font.DemiBold
            }
            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closePanel()
            }
        }

        // LEFT CARD — Wi-Fi, Ethernet and optional custom DNS.
        Rectangle {
            id: networkCard
            x: 14
            y: 48
            width: 332
            height: root.cardHeight
            radius: 16
            color: root.cardColor
            border.width: 1
            border.color: root.innerBorder

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    Layout.bottomMargin: 10
                    spacing: 10

                    // Wi-Fi toggle pill.
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 48
                        Rectangle {
                            anchors.fill: parent
                            radius: 24
                            color: root.solidButtonColor
                            border.width: 0
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "wifi"
                            color: root.solidButtonTextColor
                            font.family: root.uiFont
                            font.pixelSize: 12
                        }
                        Rectangle {
                            id: wifiTrack
                            width: 28
                            height: 16
                            radius: 8
                            x: parent.width - width - 10
                            y: (parent.height - height) / 2
                            color: root.panelColor
                            Rectangle {
                                width: 12
                                height: 12
                                radius: 6
                                y: 2
                                x: root.wifiEnabled ? parent.width - width - 2 : 2
                                color: root.textColor
                                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setWifiPower(!root.wifiEnabled)
                        }
                    }

                    // Ethernet toggle pill. Disconnect keeps the original confirmation step.
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 48
                        Rectangle {
                            anchors.fill: parent
                            radius: 24
                            color: root.solidButtonColor
                            border.width: 0
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "eth"
                            color: root.solidButtonTextColor
                            font.family: root.uiFont
                            font.pixelSize: 12
                        }
                        Rectangle {
                            width: 28
                            height: 16
                            radius: 8
                            x: parent.width - width - 10
                            y: (parent.height - height) / 2
                            color: root.panelColor
                            Rectangle {
                                width: 12
                                height: 12
                                radius: 6
                                y: 2
                                x: root.ethernetConnected ? parent.width - width - 2 : 2
                                color: root.textColor
                                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.ethernetConnected)
                                    root.confirmingEthernetDisconnect = !root.confirmingEthernetDisconnect
                                else
                                    root.connectEthernet()
                            }
                        }
                    }

                    // DNS toggle expands the lower DNS editor in this card.
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 48
                        Rectangle {
                            anchors.fill: parent
                            radius: 24
                            color: root.solidButtonColor
                            border.width: 0
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "dns"
                            color: root.solidButtonTextColor
                            font.family: root.uiFont
                            font.pixelSize: 12
                        }
                        Rectangle {
                            width: 28
                            height: 16
                            radius: 8
                            x: parent.width - width - 10
                            y: (parent.height - height) / 2
                            color: root.panelColor
                            Rectangle {
                                width: 12
                                height: 12
                                radius: 6
                                y: 2
                                x: root.dnsEnabled ? parent.width - width - 2 : 2
                                color: root.textColor
                                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setDnsMode(root.dnsEnabled ? "auto" : "custom")
                        }
                    }
                }

                // Network list and connection state.
                Item {
                    id: networkContent
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 118
                    Layout.bottomMargin: 8 * root.dnsExpansion

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.ethernetConnected || root.confirmingEthernetDisconnect
                                || root.statusText.length > 0
                            spacing: 5

                            Text {
                                Layout.fillWidth: true
                                text: root.statusText.length > 0 ? root.statusText
                                    : (root.ethernetConnected ? "Ethernet · " + (root.ethernetName || root.ethernetDevice)
                                      : "Ethernet disconnected")
                                color: root.textColor
                                font.family: root.uiFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: root.ethernetConnected
                                implicitWidth: confirmLabel.implicitWidth + 16
                                height: 24
                                radius: 8
                                color: root.confirmingEthernetDisconnect ? root.accentColor : root.selectorColor
                                Text {
                                    id: confirmLabel
                                    anchors.centerIn: parent
                                    text: root.confirmingEthernetDisconnect ? "Confirm" : "Disconnect"
                                    color: root.confirmingEthernetDisconnect ? root.contentColor : root.textColor
                                    font.family: root.uiFont
                                    font.pixelSize: 10
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.confirmingEthernetDisconnect)
                                            root.disconnectEthernet()
                                        else
                                            root.confirmingEthernetDisconnect = true
                                    }
                                }
                            }
                        }

                        ListView {
                            id: wifiListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.wifiEnabled
                            clip: true
                            spacing: 2
                            model: root.wifiNetworks

                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width
                                height: 46
                                radius: 7
                                color: wifiMouse.containsMouse ? root.selectorHoverColor : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 7
                                    spacing: 6

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.ssid
                                            color: root.textColor
                                            font.family: root.uiFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.security || "Open network"
                                            color: root.textMuted
                                            font.family: root.uiFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    Text {
                                        text: modelData.signal + "%"
                                        color: root.textMuted
                                        font.family: root.uiFont
                                        font.pixelSize: 10
                                    }
                                    Text {
                                        text: modelData.active ? "✓" : "›"
                                        color: modelData.active ? root.accentColor : root.textColor
                                        font.family: root.uiFont
                                        font.pixelSize: 14
                                    }
                                }

                                MouseArea {
                                    id: wifiMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!modelData.active)
                                            root.connectWifi(modelData.ssid, modelData.security, "")
                                    }
                                }
                            }

                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: !root.wifiEnabled
                            text: "Wi-Fi is turned off"
                            color: root.textMuted
                            font.family: root.uiFont
                            font.pixelSize: 12
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: root.wifiEnabled && root.wifiNetworks.length === 0
                            text: "No networks found. Refresh to scan."
                            color: root.textMuted
                            font.family: root.uiFont
                            font.pixelSize: 11
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }

                // This block appears only when the DNS pill is enabled.
                Rectangle {
                    id: dnsContent
                    visible: root.dnsExpansion > 0.001
                    Layout.fillWidth: true
                    Layout.preferredHeight: 124 * root.dnsExpansion
                    Layout.minimumHeight: 0
                    Layout.maximumHeight: 124
                    opacity: root.dnsExpansion
                    clip: true
                    radius: 12
                    // Keep the DNS editor on the card surface; remove the extra filled layer.
                    color: "transparent"
                    border.width: 0

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 0
                        anchors.rightMargin: 0
                        anchors.topMargin: 8
                        anchors.bottomMargin: 4
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "Custom DNS"
                                color: root.solidButtonTextColor
                                font.family: root.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: root.activeConnectionName ? root.activeConnectionName : "No active connection"
                                color: Qt.rgba(root.solidButtonTextColor.r, root.solidButtonTextColor.g, root.solidButtonTextColor.b, 0.72)
                                font.family: root.uiFont
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.maximumWidth: 110
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 8

                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                placeholderText: "IPv4 primary"
                                text: root.dnsIpv4Primary
                                selectByMouse: true
                                font.family: root.uiFont
                                font.pixelSize: 11
                                color: root.dnsFieldTextColor
                                placeholderTextColor: root.dnsFieldPlaceholderColor
                                onTextEdited: {
                                    root.dnsIpv4Primary = text
                                    root.dnsTouched = true
                                    dnsApplyTimer.restart()
                                }
                                background: Rectangle {
                                    radius: 12
                                    color: root.dnsFieldColor
                                    border.color: parent.activeFocus ? root.accentColor : root.dnsFieldBorderColor
                                    border.width: 1.25
                                }
                            }
                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                placeholderText: "IPv4 alternate"
                                text: root.dnsIpv4Alternative
                                selectByMouse: true
                                font.family: root.uiFont
                                font.pixelSize: 11
                                color: root.dnsFieldTextColor
                                placeholderTextColor: root.dnsFieldPlaceholderColor
                                onTextEdited: {
                                    root.dnsIpv4Alternative = text
                                    root.dnsTouched = true
                                    dnsApplyTimer.restart()
                                }
                                background: Rectangle {
                                    radius: 12
                                    color: root.dnsFieldColor
                                    border.color: parent.activeFocus ? root.accentColor : root.dnsFieldBorderColor
                                    border.width: 1.25
                                }
                            }
                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                placeholderText: "IPv6 primary"
                                text: root.dnsIpv6Primary
                                selectByMouse: true
                                font.family: root.uiFont
                                font.pixelSize: 11
                                color: root.dnsFieldTextColor
                                placeholderTextColor: root.dnsFieldPlaceholderColor
                                onTextEdited: {
                                    root.dnsIpv6Primary = text
                                    root.dnsTouched = true
                                    dnsApplyTimer.restart()
                                }
                                background: Rectangle {
                                    radius: 12
                                    color: root.dnsFieldColor
                                    border.color: parent.activeFocus ? root.accentColor : root.dnsFieldBorderColor
                                    border.width: 1.25
                                }
                            }
                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                placeholderText: "IPv6 alternate"
                                text: root.dnsIpv6Alternative
                                selectByMouse: true
                                font.family: root.uiFont
                                font.pixelSize: 11
                                color: root.dnsFieldTextColor
                                placeholderTextColor: root.dnsFieldPlaceholderColor
                                onTextEdited: {
                                    root.dnsIpv6Alternative = text
                                    root.dnsTouched = true
                                    dnsApplyTimer.restart()
                                }
                                background: Rectangle {
                                    radius: 12
                                    color: root.dnsFieldColor
                                    border.color: parent.activeFocus ? root.accentColor : root.dnsFieldBorderColor
                                    border.width: 1.25
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT CARD — Bluetooth controls and nearby/paired devices.
        Rectangle {
            id: bluetoothCard
            x: 364
            y: 48
            width: 332
            height: root.cardHeight
            radius: 16
            color: root.cardColor
            border.width: 1
            border.color: root.innerBorder

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                // Bluetooth master toggle.
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50

                    Rectangle {
                        anchors.fill: parent
                        radius: 25
                        color: root.solidButtonColor
                        border.width: 0
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: "bluetooth"
                        color: root.solidButtonTextColor
                        font.family: root.uiFont
                        font.pixelSize: 12
                    }

                    Rectangle {
                        id: bluetoothTrack
                        width: 30
                        height: 16
                        radius: 8
                        x: parent.width - width - 10
                        y: (parent.height - height) / 2
                        color: root.panelColor
                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            y: 2
                            x: root.bluetoothEnabled ? parent.width - width - 2 : 2
                            color: root.textColor
                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: root.adapter ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: !!root.adapter
                        onClicked: root.setBluetoothPower(!root.bluetoothEnabled)
                    }
                }

                Item {
                    id: bluetoothContent
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: root.scanning ? "Scanning for devices…" : "Devices"
                                color: root.textColor
                                font.family: root.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Rectangle {
                                width: 60
                                height: 30
                                radius: 10
                                color: scanButtonMouse.pressed ? root.solidButtonPressedColor
                                    : (scanButtonMouse.containsMouse ? root.solidButtonHoverColor : root.solidButtonColor)
                                Text {
                                    anchors.centerIn: parent
                                    text: root.scanning ? "Stop" : "Scan"
                                    color: root.solidButtonTextColor
                                    font.family: root.uiFont
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: scanButtonMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: root.bluetoothEnabled
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.toggleBluetoothScan()
                                }
                            }
                        }

                        ListView {
                            id: bluetoothListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.bluetoothEnabled && root.namedDevices.length > 0
                            clip: true
                            spacing: 3
                            model: root.namedDevices

                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width
                                height: 56
                                radius: 8
                                color: "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    spacing: 6

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name || "Bluetooth device"
                                            color: root.textColor
                                            font.family: root.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.connected ? "Connected" : (modelData.paired ? "Paired" : "Not paired")
                                            color: root.textMuted
                                            font.family: root.uiFont
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: connectLabel.implicitWidth + 22
                                        height: 32
                                        radius: 10
                                        color: bluetoothActionMouse.pressed ? root.solidButtonPressedColor
                                            : (bluetoothActionMouse.containsMouse ? root.solidButtonHoverColor : root.solidButtonColor)
                                        Text {
                                            id: connectLabel
                                            anchors.centerIn: parent
                                            text: modelData.connected ? "Disconnect" : (modelData.paired ? "Connect" : "Pair")
                                            color: root.solidButtonTextColor
                                            font.family: root.uiFont
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: bluetoothActionMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.toggleBluetoothDevice(modelData, modelData.connected)
                                        }
                                    }
                                }
                            }

                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: !root.bluetoothEnabled
                            text: "Bluetooth is turned off"
                            color: root.textMuted
                            font.family: root.uiFont
                            font.pixelSize: 12
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.bluetoothEnabled && root.namedDevices.length === 0
                            text: root.scanning ? "Searching for nearby devices…" : "No named devices found. Press Scan to search."
                            color: root.textMuted
                            font.family: root.uiFont
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }

    Dialog {
        id: passwordDialog
        title: "Connect to " + root.selectedSSID
        modal: true
        parent: Overlay.overlay
        width: 360
        padding: 20
        transformOrigin: Item.Center

        // Popup coordinates are relative to Overlay.overlay. Center against the
        // visible drawer, not the entire output or an unrelated screen origin.
        x: panel.x + (panel.width - width) / 2
        y: panel.y + (panel.height - height) / 2

        enter: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 160
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    property: "scale"
                    from: 0.96
                    to: 1
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }
        }

        exit: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: 140
                    easing.type: Easing.InCubic
                }
                NumberAnimation {
                    property: "scale"
                    from: 1
                    to: 0.96
                    duration: 180
                    easing.type: Easing.InCubic
                }
            }
        }

        header: Label {
            text: passwordDialog.title
            color: root.textColor
            font.family: root.uiFont
            font.pixelSize: 15
            font.weight: Font.DemiBold
            padding: 14
            elide: Text.ElideRight
        }

        background: Rectangle {
            color: root.panelColor
            radius: 20
            border.width: 1
            border.color: root.innerBorder
        }

        contentItem: ColumnLayout {
            spacing: 11
            Label {
                text: "Network password"
                color: root.textMuted
                font.family: root.uiFont
                font.pixelSize: 12
            }
            TextField {
                id: passwordField
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                placeholderText: "Enter password"
                echoMode: TextInput.Password
                text: root.password
                color: root.textColor
                placeholderTextColor: root.textMuted
                selectByMouse: true
                font.family: root.uiFont
                background: Rectangle {
                    radius: 12
                    color: root.selectorHoverColor
                    border.width: 1.25
                    border.color: passwordField.activeFocus ? root.accentColor : root.innerBorder
                }
                onTextChanged: root.password = text
            }
        }

        footer: RowLayout {
            spacing: 8

            Item { Layout.fillWidth: true }

            Button {
                text: "Cancel"
                implicitWidth: 94
                implicitHeight: 38
                onClicked: passwordDialog.reject()
                background: Rectangle {
                    radius: 9
                    color: parent.down || parent.hovered ? root.selectorHoverColor : root.selectorColor
                    border.width: 1
                    border.color: root.innerBorder
                }
                contentItem: Text {
                    text: parent.text
                    color: root.textColor
                    font.family: root.uiFont
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                text: "Connect"
                implicitWidth: 100
                implicitHeight: 38
                onClicked: passwordDialog.accept()
                background: Rectangle {
                    radius: 9
                    color: parent.down ? Qt.darker(root.accentColor, 1.12)
                        : (parent.hovered ? Qt.lighter(root.accentColor, 1.08) : root.accentColor)
                }
                contentItem: Text {
                    text: parent.text
                    color: root.panelColor
                    font.family: root.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        onOpened: passwordField.forceActiveFocus()
        onAccepted: root.connectWifi(root.selectedSSID, root.selectedSecurity, root.password)
    }


    Timer {
        id: dnsApplyTimer
        interval: 550
        repeat: false
        onTriggered: root.applyDnsSettings()
    }

    Process {
        id: dnsProfileReadProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                const values = text.trim().split("\n")
                if (values.length >= 4) {
                    root.dnsIpv4Primary = values[0].split(",").filter(v => v.trim().length > 0)[0] || ""
                    const ipv4 = values[0].split(",").filter(v => v.trim().length > 0)
                    root.dnsIpv4Primary = ipv4[0] || ""
                    root.dnsIpv4Alternative = ipv4[1] || ""
                    const ipv6 = values[2].split(",").filter(v => v.trim().length > 0)
                    root.dnsIpv6Primary = ipv6[0] || ""
                    root.dnsIpv6Alternative = ipv6[1] || ""
                    const hasCustomDns = values[1].trim() === "yes" || values[3].trim() === "yes"
                    root.dnsMode = hasCustomDns ? "custom" : "auto"
                    root.dnsExpansion = hasCustomDns ? 1.0 : 0.0
                    root.dnsTouched = false
                }
            }
        }
    }

    Process {
        id: dnsActionProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: root.statusText = text.trim() || "DNS updated"
        }
        stderr: StdioCollector {
            onStreamFinished: { if (text.trim()) root.statusText = text.trim() }
        }
        onExited: {
            if (root.activeConnectionDevice) {
                dnsReapplyProcess.command = ["nmcli", "device", "reapply", root.activeConnectionDevice]
                dnsReapplyProcess.running = true
            } else {
                root.refreshAll()
            }
        }
    }

    Process {
        id: dnsReapplyProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.statusText = text.trim()
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.statusText = text.trim()
            }
        }
        onExited: root.refreshAll()
    }

    Process {
        id: ethernetProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                let isConnected = false
                let connectionName = ""
                let deviceName = ""
                const lines = text.trim().split("\n")
                for (const line of lines) {
                    const fields = root.splitNmcliLine(line)
                    if (fields.length >= 3 && fields[1].toLowerCase() === "ethernet") {
                        // Keep the first wired interface even while disconnected,
                        // so the ETH pill can reconnect it.
                        if (!deviceName)
                            deviceName = fields[0]
                        // NetworkManager may report "connected (externally)" too.
                        if (fields[2].toLowerCase().startsWith("connected")) {
                            isConnected = true
                            deviceName = fields[0]
                            connectionName = fields[3] || fields[0]
                            break
                        }
                    }
                }
                root.ethernetConnected = isConnected
                root.ethernetName = connectionName
                root.ethernetDevice = deviceName
                if (isConnected) {
                    root.activeConnectionName = connectionName
                    root.activeConnectionDevice = deviceName
                    dnsProfileReadProcess.command = ["nmcli", "-g", "ipv4.dns,ipv4.ignore-auto-dns,ipv6.dns,ipv6.ignore-auto-dns", "connection", "show", connectionName]
                    dnsProfileReadProcess.running = true
                } else {
                    // Re-read active profiles so an active Wi-Fi profile replaces stale Ethernet state.
                    wifiConnectionProcess.command = [
                        "nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show", "--active"
                    ]
                    wifiConnectionProcess.running = true
                }
            }
        }
    }

    Process {
        id: wifiStatusProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled"
                if (root.wifiEnabled)
                    root.refreshNetworks()
                else
                    root.wifiNetworks = []
            }
        }
    }

    Process {
        id: wifiConnectionProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                let active = "Not connected"
                let profile = ""
                const lines = text.trim().split("\n")
                for (const line of lines) {
                    const fields = root.splitNmcliLine(line)
                    if (fields.length >= 3 && fields[1] === "802-11-wireless") {
                        active = fields[0] || "Connected"
                        profile = fields[0]
                        break
                    }
                }
                root.connectedWifi = active
                if (profile) {
                    dnsProfileReadProcess.command = ["nmcli", "-g", "ipv4.dns,ipv4.ignore-auto-dns,ipv6.dns,ipv6.ignore-auto-dns", "connection", "show", profile]
                    dnsProfileReadProcess.running = true
                }
                if (!root.ethernetConnected) {
                    root.activeConnectionName = profile
                    let device = ""
                    for (const line of lines) {
                        const fields = root.splitNmcliLine(line)
                        if (fields.length >= 3 && fields[1] === "802-11-wireless") {
                            device = fields[2]
                            break
                        }
                    }
                    root.activeConnectionDevice = device
                }
            }
        }
    }

    Process {
        id: wifiListProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                const result = []
                const seen = {}
                for (const line of lines) {
                    if (!line.length)
                        continue
                    const fields = root.splitNmcliLine(line)
                    if (fields.length < 4)
                        continue
                    const ssid = fields[1]
                    if (!ssid || seen[ssid])
                        continue
                    seen[ssid] = true
                    result.push({
                        active: fields[0] === "*",
                        ssid: ssid,
                        signal: fields[2] || "0",
                        security: fields[3] === "--" ? "" : fields[3]
                    })
                }
                result.sort((a, b) => {
                    if (a.active) return -1
                    if (b.active) return 1
                    return Number(b.signal) - Number(a.signal)
                })
                root.wifiNetworks = result
            }
        }
    }

    Process {
        id: wifiActionProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.statusText = text.trim()
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.statusText = text.trim()
            }
        }
        onExited: {
            root.connecting = false
            root.refreshAll()
        }
    }

    Process {
        id: ethernetActionProcess
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.statusText = text.trim()
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.statusText = text.trim()
            }
        }
        onExited: root.refreshAll()
    }
}
