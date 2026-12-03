import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire

import "../../theme" as SharedTheme

PanelWindow {
    id: root

    visible: false
    color: "transparent"
    implicitHeight: 360
    exclusiveZone: 0

    anchors {
        top: true
        left: true
        right: true
    }

    // Match Screenshot.qml: keep the same 8px gap below the top bar.
    margins {
        top: 8
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "audiomixer"
    WlrLayershell.keyboardFocus: root.panelOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Match Connectivity.qml: deep shared surfaces, solid color6 controls, and subtle color6 borders.
    readonly property color panelColor: SharedTheme.Theme.deep
    readonly property color tileColor: SharedTheme.Theme.deep
    readonly property color accentColor: SharedTheme.Theme.red
    readonly property color solidButtonColor: SharedTheme.Theme.cyan
    readonly property color solidButtonHoverColor: Qt.lighter(solidButtonColor, 1.08)
    readonly property color solidButtonPressedColor: Qt.darker(solidButtonColor, 1.08)
    readonly property color solidButtonTextColor: SharedTheme.Theme.deep
    readonly property color strokeColor: Qt.rgba(
        SharedTheme.Theme.cyan.r,
        SharedTheme.Theme.cyan.g,
        SharedTheme.Theme.cyan.b,
        0.30
    )
    readonly property color textColor: SharedTheme.Theme.ice
    readonly property color headerTextColor: SharedTheme.Theme.ice
    readonly property color mutedTextColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.68)
    readonly property string uiFont: SharedTheme.Theme.font

    property bool panelOpen: false
    property bool showOutputs: false
    property bool showInputs: false

    function openPanel() {
        closeTimer.stop()
        showOutputs = false
        showInputs = false
        visible = true
        panelOpen = true
        panel.forceActiveFocus()
    }

    function closePanel() {
        if (!visible || !panelOpen)
            return

        panelOpen = false
        showOutputs = false
        showInputs = false
        closeTimer.restart()
    }

    function togglePanel() {
        if (panelOpen)
            closePanel()
        else
            openPanel()
    }

    function streamCount() {
        let count = 0
        for (let i = 0; i < Pipewire.nodes.count; i++) {
            const node = Pipewire.nodes.get(i)
            if (node.isStream && node.audio !== null)
                count++
        }
        return count
    }

    Timer {
        id: closeTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (!root.panelOpen)
                root.visible = false
        }
    }

    IpcHandler {
        target: "audiomixer"

        function toggle(): void { root.togglePanel() }
        function open(): void { root.openPanel() }
        function close(): void { root.closePanel() }
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    Item {
        id: panel

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.panelOpen ? 710 : 0
        height: 350
        opacity: root.panelOpen ? 1 : 0
        scale: root.panelOpen ? 1 : 0.96
        focus: root.panelOpen
        clip: true

        // Match Screenshot.qml's drawer expansion, fade and scale timings.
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

        Rectangle {
            anchors.fill: parent
            radius: 22
            color: root.panelColor
        }

        Text {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: 14
            anchors.leftMargin: 18
            text: "Audio Settings"
            color: root.headerTextColor
            font.family: root.uiFont
            font.pixelSize: 13
            font.weight: Font.DemiBold
            z: 10
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 50
            anchors.bottomMargin: 14
            spacing: 14

            // Left side: output and microphone controls.
            ColumnLayout {
                Layout.preferredWidth: 420
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                Rectangle {
                    id: outputCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: root.tileColor
                    border.width: 1
                    border.color: root.strokeColor

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 15
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "OUTPUT"
                                color: root.textColor
                                font.family: root.uiFont
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: Pipewire.defaultAudioSink?.audio
                                    ? Math.round(Pipewire.defaultAudioSink.audio.volume * 100) + "%"
                                    : "--"
                                color: root.textColor
                                font.family: root.uiFont
                                font.pixelSize: 11
                            }
                        }

                        Button {
                            id: outputSelector
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            padding: 10
                            flat: true
                            text: Pipewire.defaultAudioSink
                                ? (Pipewire.defaultAudioSink.description || Pipewire.defaultAudioSink.name)
                                : "Select audio output"

                            contentItem: RowLayout {
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: outputSelector.text
                                    color: root.solidButtonTextColor
                                    font.family: root.uiFont
                                    font.pixelSize: 11
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "▾"
                                    color: root.solidButtonTextColor
                                    font.family: root.uiFont
                                    font.pixelSize: 14
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }

                            background: Rectangle {
                                radius: 10
                                color: outputSelector.down
                                    ? root.solidButtonPressedColor
                                    : (outputSelector.hovered ? root.solidButtonHoverColor : root.solidButtonColor)
                            }

                            onClicked: {
                                root.showOutputs = !root.showOutputs
                                root.showInputs = false
                            }
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Slider {
                                id: outputSlider
                                Layout.fillWidth: true
                                implicitHeight: 22
                                from: 0
                                to: 1
                                value: Pipewire.defaultAudioSink?.audio
                                    ? Pipewire.defaultAudioSink.audio.volume : 0
                                enabled: !!Pipewire.defaultAudioSink?.audio
                                onMoved: {
                                    const audio = Pipewire.defaultAudioSink?.audio
                                    if (audio) audio.volume = value
                                }
                                background: Rectangle {
                                    x: outputSlider.leftPadding
                                    y: outputSlider.topPadding + outputSlider.availableHeight / 2 - height / 2
                                    width: outputSlider.availableWidth
                                    height: 6
                                    radius: 3
                                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)
                                    Rectangle {
                                        width: outputSlider.visualPosition * parent.width
                                        height: parent.height
                                        radius: 3
                                        color: root.solidButtonColor
                                    }
                                }
                                handle: Rectangle {
                                    x: outputSlider.leftPadding + outputSlider.visualPosition * (outputSlider.availableWidth - width)
                                    y: outputSlider.topPadding + outputSlider.availableHeight / 2 - height / 2
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: root.textColor
                                }
                            }

                            Button {
                                id: outputMuteButton
                                text: Pipewire.defaultAudioSink?.audio?.muted ? "UNMUTE" : "MUTE"
                                Layout.preferredWidth: 72
                                Layout.preferredHeight: 30
                                padding: 0
                                flat: true
                                font.family: root.uiFont
                                font.pixelSize: 10
                                font.bold: true
                                contentItem: Text {
                                    text: outputMuteButton.text
                                    color: Pipewire.defaultAudioSink?.audio?.muted
                                        ? root.textColor : root.solidButtonTextColor
                                    font: outputMuteButton.font
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                background: Rectangle {
                                    radius: 9
                                    color: Pipewire.defaultAudioSink?.audio?.muted
                                        ? (outputMuteButton.down ? Qt.darker(root.accentColor, 1.12)
                                            : (outputMuteButton.hovered ? Qt.lighter(root.accentColor, 1.10) : root.accentColor))
                                        : (outputMuteButton.down ? root.solidButtonPressedColor
                                            : (outputMuteButton.hovered ? root.solidButtonHoverColor : root.solidButtonColor))
                                }
                                onClicked: {
                                    const audio = Pipewire.defaultAudioSink?.audio
                                    if (audio) audio.muted = !audio.muted
                                }
                            }
                        }
                    }

                    // Device list overlays the card only when requested.
                    Rectangle {
                        anchors.fill: parent
                        visible: root.showOutputs
                        radius: 16
                        color: root.tileColor
                        z: 5

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "SELECT OUTPUT"
                                    color: root.textColor
                                    font.family: root.uiFont
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Button {
                                    text: "×"
                                    flat: true
                                    padding: 0
                                    contentItem: Text {
                                        text: parent.text
                                        color: root.textColor
                                        font.pixelSize: 20
                                    }
                                    background: Rectangle { color: "transparent" }
                                    onClicked: root.showOutputs = false
                                }
                            }

                            ScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: availableWidth

                                ColumnLayout {
                                    width: parent.width
                                    spacing: 3

                                    Repeater {
                                        model: Pipewire.nodes
                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: visible ? 34 : 0
                                            visible: modelData.isSink && !modelData.isStream
                                            radius: 8
                                            color: Pipewire.defaultAudioSink === modelData
                                                ? Qt.rgba(root.solidButtonColor.r, root.solidButtonColor.g, root.solidButtonColor.b, 0.16)
                                                : "transparent"

                                            PwObjectTracker { objects: [modelData] }

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 9
                                                anchors.rightMargin: 9
                                                verticalAlignment: Text.AlignVCenter
                                                text: (Pipewire.defaultAudioSink === modelData ? "✓  " : "") + (modelData.description || modelData.name)
                                                color: root.textColor
                                                font.family: root.uiFont
                                                font.pixelSize: 12
                                                elide: Text.ElideRight
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: {
                                                    Pipewire.preferredDefaultAudioSink = modelData
                                                    root.showOutputs = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: inputCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: root.tileColor
                    border.width: 1
                    border.color: root.strokeColor

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 15
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "MICROPHONE"
                                color: root.textColor
                                font.family: root.uiFont
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: Pipewire.defaultAudioSource?.audio
                                    ? Math.round(Pipewire.defaultAudioSource.audio.volume * 100) + "%"
                                    : "--"
                                color: root.textColor
                                font.family: root.uiFont
                                font.pixelSize: 11
                            }
                        }

                        Button {
                            id: inputSelector
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            padding: 10
                            flat: true
                            text: Pipewire.defaultAudioSource
                                ? (Pipewire.defaultAudioSource.description || Pipewire.defaultAudioSource.name)
                                : "Select microphone"

                            contentItem: RowLayout {
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: inputSelector.text
                                    color: root.solidButtonTextColor
                                    font.family: root.uiFont
                                    font.pixelSize: 11
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "▾"
                                    color: root.solidButtonTextColor
                                    font.family: root.uiFont
                                    font.pixelSize: 14
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }

                            background: Rectangle {
                                radius: 10
                                color: inputSelector.down
                                    ? root.solidButtonPressedColor
                                    : (inputSelector.hovered ? root.solidButtonHoverColor : root.solidButtonColor)
                            }

                            onClicked: {
                                root.showInputs = !root.showInputs
                                root.showOutputs = false
                            }
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Slider {
                                id: inputSlider
                                Layout.fillWidth: true
                                implicitHeight: 22
                                from: 0
                                to: 1
                                value: Pipewire.defaultAudioSource?.audio
                                    ? Pipewire.defaultAudioSource.audio.volume : 0
                                enabled: !!Pipewire.defaultAudioSource?.audio
                                onMoved: {
                                    const audio = Pipewire.defaultAudioSource?.audio
                                    if (audio) audio.volume = value
                                }
                                background: Rectangle {
                                    x: inputSlider.leftPadding
                                    y: inputSlider.topPadding + inputSlider.availableHeight / 2 - height / 2
                                    width: inputSlider.availableWidth
                                    height: 6
                                    radius: 3
                                    color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)
                                    Rectangle {
                                        width: inputSlider.visualPosition * parent.width
                                        height: parent.height
                                        radius: 3
                                        color: root.solidButtonColor
                                    }
                                }
                                handle: Rectangle {
                                    x: inputSlider.leftPadding + inputSlider.visualPosition * (inputSlider.availableWidth - width)
                                    y: inputSlider.topPadding + inputSlider.availableHeight / 2 - height / 2
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: root.textColor
                                }
                            }

                            Button {
                                id: inputMuteButton
                                text: Pipewire.defaultAudioSource?.audio?.muted ? "UNMUTE" : "MUTE"
                                Layout.preferredWidth: 72
                                Layout.preferredHeight: 30
                                padding: 0
                                flat: true
                                font.family: root.uiFont
                                font.pixelSize: 10
                                font.bold: true
                                contentItem: Text {
                                    text: inputMuteButton.text
                                    color: Pipewire.defaultAudioSource?.audio?.muted
                                        ? root.textColor : root.solidButtonTextColor
                                    font: inputMuteButton.font
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                background: Rectangle {
                                    radius: 9
                                    color: Pipewire.defaultAudioSource?.audio?.muted
                                        ? (inputMuteButton.down ? Qt.darker(root.accentColor, 1.12)
                                            : (inputMuteButton.hovered ? Qt.lighter(root.accentColor, 1.10) : root.accentColor))
                                        : (inputMuteButton.down ? root.solidButtonPressedColor
                                            : (inputMuteButton.hovered ? root.solidButtonHoverColor : root.solidButtonColor))
                                }
                                onClicked: {
                                    const audio = Pipewire.defaultAudioSource?.audio
                                    if (audio) audio.muted = !audio.muted
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.showInputs
                        radius: 16
                        color: root.tileColor
                        z: 5

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "SELECT MICROPHONE"
                                    color: root.textColor
                                    font.family: root.uiFont
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Button {
                                    text: "×"
                                    flat: true
                                    padding: 0
                                    contentItem: Text {
                                        text: parent.text
                                        color: root.textColor
                                        font.pixelSize: 20
                                    }
                                    background: Rectangle { color: "transparent" }
                                    onClicked: root.showInputs = false
                                }
                            }

                            ScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: availableWidth

                                ColumnLayout {
                                    width: parent.width
                                    spacing: 3

                                    Repeater {
                                        model: Pipewire.nodes
                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: visible ? 34 : 0
                                            visible: !modelData.isSink && !modelData.isStream
                                            radius: 8
                                            color: Pipewire.defaultAudioSource === modelData
                                                ? Qt.rgba(root.solidButtonColor.r, root.solidButtonColor.g, root.solidButtonColor.b, 0.16)
                                                : "transparent"

                                            PwObjectTracker { objects: [modelData] }

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 9
                                                anchors.rightMargin: 9
                                                verticalAlignment: Text.AlignVCenter
                                                text: (Pipewire.defaultAudioSource === modelData ? "✓  " : "") + (modelData.description || modelData.name)
                                                color: root.textColor
                                                font.family: root.uiFont
                                                font.pixelSize: 12
                                                elide: Text.ElideRight
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: {
                                                    Pipewire.preferredDefaultAudioSource = modelData
                                                    root.showInputs = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right side: every active application stream, kept deliberately plain.
            Rectangle {
                id: streamsCard
                Layout.preferredWidth: 242
                Layout.fillHeight: true
                radius: 16
                color: root.tileColor
                border.width: 1
                border.color: root.strokeColor

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "AUDIO SOURCES"
                            color: root.textColor
                            font.family: root.uiFont
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.streamCount().toString()
                            color: root.textColor
                            font.family: root.uiFont
                            font.pixelSize: 11
                        }
                    }

                    ScrollView {
                        id: streamsScroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: availableWidth
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                        ColumnLayout {
                            width: streamsScroll.availableWidth
                            spacing: 8

                            Repeater {
                                model: Pipewire.nodes

                                delegate: Item {
                                    id: streamRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    visible: modelData.isStream && modelData.audio !== null
                                    implicitHeight: visible ? streamContent.implicitHeight + 8 : 0

                                    PwObjectTracker { objects: [streamRow.modelData] }

                                    ColumnLayout {
                                        id: streamContent
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        spacing: 4

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Text {
                                                Layout.fillWidth: true
                                                text: streamRow.modelData.description || streamRow.modelData.name
                                                color: root.textColor
                                                font.family: root.uiFont
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                text: streamRow.modelData.audio
                                                    ? Math.round(streamRow.modelData.audio.volume * 100) + "%"
                                                    : "--"
                                                color: root.textColor
                                                font.family: root.uiFont
                                                font.pixelSize: 10
                                            }

                                            Button {
                                                id: streamMuteButton
                                                text: streamRow.modelData.audio?.muted ? "UNMUTE" : "MUTE"
                                                flat: true
                                                padding: 0
                                                implicitWidth: 62
                                                implicitHeight: 28
                                                enabled: !!streamRow.modelData.audio
                                                contentItem: Text {
                                                    text: streamMuteButton.text
                                                    color: streamRow.modelData.audio?.muted
                                                        ? root.textColor : root.solidButtonTextColor
                                                    font.family: root.uiFont
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                }
                                                background: Rectangle {
                                                    radius: 8
                                                    color: streamRow.modelData.audio?.muted
                                                        ? (streamMuteButton.down
                                                            ? Qt.darker(root.accentColor, 1.12)
                                                            : (streamMuteButton.hovered
                                                                ? Qt.lighter(root.accentColor, 1.10)
                                                                : root.accentColor))
                                                        : (streamMuteButton.down
                                                            ? root.solidButtonPressedColor
                                                            : (streamMuteButton.hovered
                                                                ? root.solidButtonHoverColor
                                                                : root.solidButtonColor))
                                                }
                                                onClicked: {
                                                    const audio = streamRow.modelData.audio
                                                    if (audio) audio.muted = !audio.muted
                                                }
                                            }
                                        }

                                        Slider {
                                            id: streamSlider
                                            Layout.fillWidth: true
                                            implicitHeight: 18
                                            from: 0
                                            to: 1
                                            value: streamRow.modelData.audio
                                                ? streamRow.modelData.audio.volume : 0
                                            enabled: !!streamRow.modelData.audio
                                            onMoved: {
                                                const audio = streamRow.modelData.audio
                                                if (audio) audio.volume = value
                                            }
                                            background: Rectangle {
                                                x: streamSlider.leftPadding
                                                y: streamSlider.topPadding + streamSlider.availableHeight / 2 - height / 2
                                                width: streamSlider.availableWidth
                                                height: 5
                                                radius: 3
                                                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)
                                                Rectangle {
                                                    width: streamSlider.visualPosition * parent.width
                                                    height: parent.height
                                                    radius: 3
                                                    color: root.solidButtonColor
                                                }
                                            }
                                            handle: Rectangle {
                                                x: streamSlider.leftPadding + streamSlider.visualPosition * (streamSlider.availableWidth - width)
                                                y: streamSlider.topPadding + streamSlider.availableHeight / 2 - height / 2
                                                width: 8
                                                height: 8
                                                radius: 4
                                                color: root.textColor
                                            }
                                        }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: 1
                                        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)
                                    }
                                }
                            }

                            Text {
                                visible: root.streamCount() === 0
                                Layout.fillWidth: true
                                text: "No running audio sources"
                                color: root.mutedTextColor
                                font.family: root.uiFont
                                font.pixelSize: 11
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
        }

        // Close control, inset from the panel edges and clearly marked with X.
        Rectangle {
            width: 28
            height: 28
            radius: 14
            color: root.accentColor
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 12
            anchors.rightMargin: 16
            z: 20

            Text {
                anchors.centerIn: parent
                text: "×"
                color: root.textColor
                font.family: root.uiFont
                font.pixelSize: 19
                font.weight: Font.DemiBold
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closePanel()
            }
        }
    }
}
