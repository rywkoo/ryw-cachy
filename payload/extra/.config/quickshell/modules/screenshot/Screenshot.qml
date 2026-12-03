import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Windows-style screenshot mode picker for Hyprland.
// Toggle with: qs ipc call screenshot toggle
PanelWindow {
    id: root

    visible: false
    color: "transparent"
    implicitHeight: 82
    exclusiveZone: 0

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: 8
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "screenshot-picker"

    property bool panelOpen: false
    property bool opening: false
    property color walBackground: "#202127"
    property color walForeground: "#e6e6e9"
    property color walAccent: "#8ab4f8"
    property color walHover: "#f38ba8"
    property color walMuted: "#a1a3ad"

    readonly property color walSurface: Qt.lighter(walBackground, 1.12)
    readonly property color walBorder: Qt.lighter(walBackground, 1.28)
    readonly property string home: Quickshell.env("HOME")
    readonly property string screenshotDir: home + "/Pictures/Screenshots"

    property string pendingMode: ""

    function togglePanel() {
        if (panelOpen || opening)
            closePanel()
        else
            openPanel()
    }

    function openPanel() {
        if (captureProcess.running || opening || panelOpen)
            return

        launchTimer.stop()
        closeTimer.stop()

        // Refresh Pywal colors whenever the picker opens.
        if (!paletteProcess.running)
            paletteProcess.running = true

        // Freeze immediately on the keybind, before showing the toolbar.
        // Hyprshot itself uses this same hyprpicker process while selecting.
        opening = true
        freezeProcess.running = true
        freezeReadyTimer.restart()
    }

    function closePanel() {
        freezeReadyTimer.stop()
        opening = false
        panelOpen = false
        closeTimer.restart()

        // Escape/close cancels the pending capture and unfreezes the desktop.
        if (!captureProcess.running) {
            freezeProcess.running = false
            pendingMode = ""
        }
    }

    function capture(mode) {
        if (captureProcess.running)
            return

        pendingMode = mode
        panelOpen = false
        closeTimer.restart()
        launchTimer.restart()
    }

    function startCapture() {
        if (!pendingMode.length)
            return

        // The desktop was already frozen by the keybind. Do not pass -z
        // again: keep the existing hyprpicker freeze alive during selection.
        root.visible = false

        captureProcess.command = [
            "hyprshot",
            "-m", pendingMode,
            "-o", screenshotDir
        ]
        captureProcess.running = true
        pendingMode = ""
    }

    Timer {
        id: freezeReadyTimer
        interval: 200
        repeat: false
        onTriggered: {
            root.opening = false
            root.visible = true
            root.panelOpen = true
        }
    }

    Timer {
        id: closeTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!root.panelOpen && !root.pendingMode.length)
                root.visible = false
        }
    }

    Timer {
        id: launchTimer
        interval: 220
        repeat: false
        onTriggered: root.startCapture()
    }

    IpcHandler {
        target: "screenshot"

        function toggle() {
            root.togglePanel()
        }

        function open() {
            root.openPanel()
        }

        function close() {
            root.closePanel()
        }
    }

    Process {
        id: paletteProcess
        command: ["cat", root.home + "/.cache/wal/colors.json"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data.special && data.special.background)
                        root.walBackground = data.special.background
                    if (data.special && data.special.foreground)
                        root.walForeground = data.special.foreground
                    if (data.colors && data.colors.color6)
                        root.walAccent = data.colors.color6
                    if (data.colors && data.colors.color1)
                        root.walHover = data.colors.color1
                    if (data.colors && data.colors.color4)
                        root.walMuted = data.colors.color4
                } catch (e) {
                    console.warn("Screenshot: could not load Pywal colors:", e)
                }
            }
        }
    }

    Process {
        id: freezeProcess
        command: ["hyprpicker", "-r", "-z"]

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("Screenshot freeze process exited with code", exitCode)
        }
    }

    Process {
        id: captureProcess
        command: []

        onExited: (exitCode, exitStatus) => {
            // Release the frozen frame after Hyprshot finishes or is cancelled.
            freezeProcess.running = false
            if (exitCode !== 0)
                console.warn("Hyprshot exited with code", exitCode)
        }
    }

    Component.onCompleted: paletteProcess.running = true

    Item {
        id: panelContent
        anchors.fill: parent
        focus: root.panelOpen

        Keys.onEscapePressed: root.closePanel()

        Rectangle {
            id: toolbar

            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter

            width: root.panelOpen ? 390 : 0
            height: 66
            radius: 17
            color: root.walBackground
            border.color: root.walBorder
            border.width: 1
            clip: true

            opacity: root.panelOpen ? 1 : 0
            scale: root.panelOpen ? 1 : 0.96

            Behavior on width {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on opacity {
                NumberAnimation { duration: 160 }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 7
                spacing: 5

                Button {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    padding: 5

                    background: Rectangle {
                        radius: 11
                        color: parent.down ? root.walAccent
                            : (parent.hovered ? root.walSurface : "transparent")
                        border.width: parent.hovered ? 1 : 0
                        border.color: root.walBorder
                    }

                    contentItem: RowLayout {
                        spacing: 6
                        Text {
                            text: "󰍹"
                            color: parent.parent.down ? root.walBackground
                                : (parent.parent.hovered ? root.walAccent : root.walForeground)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 20
                        }
                        ColumnLayout {
                            spacing: 1
                            Text {
                                text: "Monitor"
                                color: root.walForeground
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: "Entire display"
                                color: root.walMuted
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 8
                            }
                        }
                    }
                    onClicked: root.capture("output")
                }

                Button {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    padding: 5

                    background: Rectangle {
                        radius: 11
                        color: parent.down ? root.walAccent
                            : (parent.hovered ? root.walSurface : "transparent")
                        border.width: parent.hovered ? 1 : 0
                        border.color: root.walBorder
                    }

                    contentItem: RowLayout {
                        spacing: 6
                        Text {
                            text: "󰖲"
                            color: parent.parent.down ? root.walBackground
                                : (parent.parent.hovered ? root.walAccent : root.walForeground)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 20
                        }
                        ColumnLayout {
                            spacing: 1
                            Text {
                                text: "Window"
                                color: root.walForeground
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: "App window"
                                color: root.walMuted
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 8
                            }
                        }
                    }
                    onClicked: root.capture("window")
                }

                Button {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    padding: 5

                    background: Rectangle {
                        radius: 11
                        color: parent.down ? root.walAccent
                            : (parent.hovered ? root.walSurface : "transparent")
                        border.width: parent.hovered ? 1 : 0
                        border.color: root.walBorder
                    }

                    contentItem: RowLayout {
                        spacing: 6
                        Text {
                            text: "󰆞"
                            color: parent.parent.down ? root.walBackground
                                : (parent.parent.hovered ? root.walAccent : root.walForeground)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 20
                        }
                        ColumnLayout {
                            spacing: 1
                            Text {
                                text: "Snip"
                                color: root.walForeground
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: "Select area"
                                color: root.walMuted
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 8
                            }
                        }
                    }
                    onClicked: root.capture("region")
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.topMargin: 8
                    Layout.bottomMargin: 8
                    color: root.walBorder
                }

                Button {
                    Layout.preferredWidth: 38
                    Layout.fillHeight: true
                    text: "󰅖"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 17
                    padding: 0

                    background: Rectangle {
                        radius: 11
                        color: parent.down
                            ? root.walHover
                            : (parent.hovered ? root.walSurface : "transparent")
                    }

                    contentItem: Text {
                        text: parent.text
                        color: parent.down ? root.walBackground : root.walMuted
                        font: parent.font
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    onClicked: root.closePanel()
                }
            }
        }
    }

}
