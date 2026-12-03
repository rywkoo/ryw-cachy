import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../theme" as SharedTheme

// Power menu for Hyprland.
// Toggle with: qs ipc call power toggle
PanelWindow {
    id: root

    visible: false
    color: "transparent"
    // Full-screen transparent overlay lets confirmation dialogs center on the screen.
    exclusiveZone: 0

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }

    // Match Screenshot.qml and the other redesigned drawers.
    margins {
        top: 8
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "power-menu"
    WlrLayershell.keyboardFocus: root.panelOpen
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    readonly property color panelColor: SharedTheme.Theme.deep
    readonly property color tileColor: SharedTheme.Theme.cyan
    readonly property color textColor: SharedTheme.Theme.ice
    readonly property string uiFont: SharedTheme.Theme.font

    property bool panelOpen: false
    property string pendingAction: ""
    property int selectedActionIndex: 0
    // 0 = No (safe default), 1 = Yes.
    property int selectedDialogButton: 0
    property var queuedCommand: []

    function openPanel() {
        closeTimer.stop()
        actionTimer.stop()
        pendingAction = ""
        selectedActionIndex = 0
        visible = true
        panelOpen = true
        Qt.callLater(function() { drawer.forceActiveFocus() })
    }

    function closePanel() {
        if (!visible || !panelOpen)
            return

        pendingAction = ""
        panelOpen = false
        closeTimer.restart()
    }

    function togglePanel() {
        if (panelOpen)
            closePanel()
        else
            openPanel()
    }

    function requestConfirmation(action, index) {
        pendingAction = action
        if (index !== undefined)
            selectedActionIndex = index
        selectedDialogButton = 0
        Qt.callLater(function() { confirmationCard.forceActiveFocus() })
    }

    function cancelConfirmation() {
        pendingAction = ""
        Qt.callLater(function() { drawer.forceActiveFocus() })
    }

    function runCommand(command) {
        if (actionProcess.running)
            return

        pendingAction = ""
        queuedCommand = command
        closePanel()
        actionTimer.restart()
    }

    function confirmAction() {
        const action = pendingAction
        if (!action)
            return

        if (action === "lock")
            runCommand(["hyprlock"])
        else if (action === "logout")
            runCommand(["hyprctl", "dispatch", "exit"])
        else if (action === "reboot")
            runCommand(["systemctl", "reboot"])
        else if (action === "shutdown")
            runCommand(["systemctl", "poweroff"])
    }

    Timer {
        id: closeTimer
        // Match the 180ms close hand-off used by AudioMixer and Screenshot.
        interval: 180
        repeat: false
        onTriggered: {
            if (!root.panelOpen)
                root.visible = false
        }
    }

    Timer {
        id: actionTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (root.queuedCommand.length > 0 && !actionProcess.running) {
                actionProcess.command = root.queuedCommand
                root.queuedCommand = []
                actionProcess.running = true
            }
        }
    }

    Process {
        id: actionProcess
        command: []

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("Power action failed with exit code", exitCode)
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void { root.togglePanel() }
        function open(): void { root.openPanel() }
        function close(): void { root.closePanel() }
    }

    Item {
        id: drawer
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.panelOpen ? 710 : 0
        height: 200
        opacity: root.panelOpen ? 1 : 0
        scale: root.panelOpen ? 1 : 0.96
        focus: root.panelOpen && root.pendingAction.length === 0
        clip: true

        // Same expansion, fade, scale and easing as Screenshot.qml.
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

        Keys.onEscapePressed: root.closePanel()

        // The four actions form one horizontal row. All arrow directions
        // cycle predictably, and Enter/Space activates the highlighted tile.
        Keys.onPressed: function(event) {
            if (root.pendingAction.length > 0)
                return

            if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                root.selectedActionIndex = (root.selectedActionIndex + 3) % 4
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                root.selectedActionIndex = (root.selectedActionIndex + 1) % 4
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                switch (root.selectedActionIndex) {
                case 0: root.requestConfirmation("lock", 0); break
                case 1: root.requestConfirmation("logout", 1); break
                case 2: root.requestConfirmation("reboot", 2); break
                case 3: root.requestConfirmation("shutdown", 3); break
                }
                event.accepted = true
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 24
            color: root.panelColor
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 17
            anchors.rightMargin: 17
            anchors.topMargin: 20
            anchors.bottomMargin: 20
            spacing: 12

            Button {
                id: lockButton
                Layout.preferredWidth: 160
                Layout.preferredHeight: 160
                Layout.minimumWidth: 160
                Layout.maximumWidth: 160
                Layout.minimumHeight: 160
                Layout.maximumHeight: 160
                focusPolicy: Qt.NoFocus
                padding: 0
                ToolTip.visible: hovered
                ToolTip.text: "Lock screen"

                background: Rectangle {
                    radius: 18
                    color: lockButton.down ? Qt.darker(root.tileColor, 1.10)
                        : (lockButton.hovered || (drawer.activeFocus && root.selectedActionIndex === 0)) ? root.tileColor
                        : root.panelColor
                    border.width: 1.5
                    border.color: root.tileColor
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                contentItem: Text {
                    text: "\uf023"
                    color: lockButton.hovered || lockButton.down || (drawer.activeFocus && root.selectedActionIndex === 0) ? root.panelColor : root.tileColor
                    font.family: root.uiFont
                    font.pixelSize: 58
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: root.requestConfirmation("lock", 0)
            }

            Button {
                id: logoutButton
                Layout.preferredWidth: 160
                Layout.preferredHeight: 160
                Layout.minimumWidth: 160
                Layout.maximumWidth: 160
                Layout.minimumHeight: 160
                Layout.maximumHeight: 160
                focusPolicy: Qt.NoFocus
                padding: 0
                ToolTip.visible: hovered
                ToolTip.text: "Log out of Hyprland"

                background: Rectangle {
                    radius: 18
                    color: logoutButton.down ? Qt.darker(root.tileColor, 1.10)
                        : (logoutButton.hovered || (drawer.activeFocus && root.selectedActionIndex === 1)) ? root.tileColor
                        : root.panelColor
                    border.width: 1.5
                    border.color: root.tileColor
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                contentItem: Text {
                    text: "\uf2f5"
                    color: logoutButton.hovered || logoutButton.down || (drawer.activeFocus && root.selectedActionIndex === 1) ? root.panelColor : root.tileColor
                    font.family: root.uiFont
                    font.pixelSize: 58
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: root.requestConfirmation("logout", 1)
            }

            Button {
                id: rebootButton
                Layout.preferredWidth: 160
                Layout.preferredHeight: 160
                Layout.minimumWidth: 160
                Layout.maximumWidth: 160
                Layout.minimumHeight: 160
                Layout.maximumHeight: 160
                focusPolicy: Qt.NoFocus
                padding: 0
                ToolTip.visible: hovered
                ToolTip.text: "Restart computer"

                background: Rectangle {
                    radius: 18
                    color: rebootButton.down ? Qt.darker(root.tileColor, 1.10)
                        : (rebootButton.hovered || (drawer.activeFocus && root.selectedActionIndex === 2)) ? root.tileColor
                        : root.panelColor
                    border.width: 1.5
                    border.color: root.tileColor
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                contentItem: Text {
                    text: "\uf021"
                    color: rebootButton.hovered || rebootButton.down || (drawer.activeFocus && root.selectedActionIndex === 2) ? root.panelColor : root.tileColor
                    font.family: root.uiFont
                    font.pixelSize: 58
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: root.requestConfirmation("reboot", 2)
            }

            Button {
                id: shutdownButton
                Layout.preferredWidth: 160
                Layout.preferredHeight: 160
                Layout.minimumWidth: 160
                Layout.maximumWidth: 160
                Layout.minimumHeight: 160
                Layout.maximumHeight: 160
                focusPolicy: Qt.NoFocus
                padding: 0
                ToolTip.visible: hovered
                ToolTip.text: "Shut down computer"

                background: Rectangle {
                    radius: 18
                    color: shutdownButton.down ? Qt.darker(root.tileColor, 1.10)
                        : (shutdownButton.hovered || (drawer.activeFocus && root.selectedActionIndex === 3)) ? root.tileColor
                        : root.panelColor
                    border.width: 1.5
                    border.color: root.tileColor
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                contentItem: Text {
                    text: "\uf011"
                    color: shutdownButton.hovered || shutdownButton.down || (drawer.activeFocus && root.selectedActionIndex === 3) ? root.panelColor : root.tileColor
                    font.family: root.uiFont
                    font.pixelSize: 58
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: root.requestConfirmation("shutdown", 3)
            }
        }



    }

    // Screen-level overlay: never nested inside drawer (drawer is clipped while opening).
// Full-screen confirmation layer. Coordinates extend beyond the top drawer.
Rectangle {
    id: confirmationScrim
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.58)
    opacity: root.pendingAction.length > 0 ? 1 : 0
    visible: root.pendingAction.length > 0 || opacity > 0.001
    enabled: root.pendingAction.length > 0
    z: 100

    Behavior on opacity {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.cancelConfirmation()
    }

    Rectangle {
        id: confirmationCard
        anchors.centerIn: parent
        width: 340
        height: 148
        radius: 20
        color: root.panelColor
        border.width: 0
        opacity: root.pendingAction.length > 0 ? 1 : 0
        scale: root.pendingAction.length > 0 ? 1 : 0.88
        focus: root.pendingAction.length > 0

        Keys.onEscapePressed: root.cancelConfirmation()
        Keys.onPressed: function(event) {
            if (root.pendingAction.length === 0)
                return

            if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                root.selectedDialogButton = 0
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                root.selectedDialogButton = 1
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (root.selectedDialogButton === 0)
                    root.cancelConfirmation()
                else
                    root.confirmAction()
                event.accepted = true
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 0.35 }
        }

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 18

            Text {
                Layout.fillWidth: true
                text: "Are you sure?"
                color: root.textColor
                font.family: root.uiFont
                font.pixelSize: 20
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Button {
                    id: noButton
                    Layout.fillWidth: true
                    implicitHeight: 42
                    text: "No"
                    focusPolicy: Qt.NoFocus

                    background: Rectangle {
                        radius: 12
                        color: noButton.down ? Qt.darker(root.tileColor, 1.10)
                            : (noButton.hovered || (confirmationCard.activeFocus && root.selectedDialogButton === 0)) ? root.tileColor
                            : root.panelColor
                        border.width: 1.5
                        border.color: root.tileColor
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    contentItem: Text {
                        text: noButton.text
                        color: noButton.hovered || noButton.down || (confirmationCard.activeFocus && root.selectedDialogButton === 0) ? root.panelColor : root.tileColor
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    onClicked: root.cancelConfirmation()
                }

                Button {
                    id: yesButton
                    Layout.fillWidth: true
                    implicitHeight: 42
                    text: "Yes"
                    focusPolicy: Qt.NoFocus

                    background: Rectangle {
                        radius: 12
                        color: yesButton.down ? Qt.darker(root.tileColor, 1.10)
                            : (yesButton.hovered || (confirmationCard.activeFocus && root.selectedDialogButton === 1)) ? root.tileColor
                            : root.panelColor
                        border.width: 1.5
                        border.color: root.tileColor
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    contentItem: Text {
                        text: yesButton.text
                        color: yesButton.hovered || yesButton.down || (confirmationCard.activeFocus && root.selectedDialogButton === 1) ? root.panelColor : root.tileColor
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    onClicked: root.confirmAction()
                }
            }
        }
    }
}

}
