import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

import "../../theme" as SharedTheme

PanelWindow {
    id: root

    visible: false
    color: "transparent"
    implicitHeight: 232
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
    WlrLayershell.namespace: "music-player"
    WlrLayershell.keyboardFocus: root.panelOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property color panelColor: SharedTheme.Theme.deep
    readonly property color textColor: SharedTheme.Theme.ice
    readonly property color accentColor: SharedTheme.Theme.cyan
    readonly property color mutedColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.58)
    readonly property color controlColor: Qt.lighter(panelColor, 1.18)
    readonly property color controlHoverColor: accentColor
    readonly property string uiFont: SharedTheme.Theme.font

    property bool panelOpen: false

    // Prefer the player that is actively playing. If everything is paused,
    // keep the first registered MPRIS player available for resume/controls.
    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const list = root.players || []
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying)
                return list[i]
        }
        return list.length > 0 ? list[0] : null
    }

    function openPanel() {
        closeTimer.stop()
        visible = true
        panelOpen = true
        Qt.callLater(function() { drawer.forceActiveFocus() })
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

    function formatTime(seconds) {
        const total = Math.max(0, Math.floor(Number(seconds) || 0))
        const minutes = Math.floor(total / 60)
        const remainder = total % 60
        return minutes + ":" + (remainder < 10 ? "0" : "") + remainder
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
        target: "music"

        function toggle(): void { root.togglePanel() }
        function open(): void { root.openPanel() }
        function close(): void { root.closePanel() }
        function previous(): void {
            if (root.activePlayer && root.activePlayer.canGoPrevious)
                root.activePlayer.previous()
        }
        function playPause(): void {
            if (root.activePlayer && root.activePlayer.canTogglePlaying)
                root.activePlayer.togglePlaying()
        }
        function next(): void {
            if (root.activePlayer && root.activePlayer.canGoNext)
                root.activePlayer.next()
        }
    }

    // Track the system default output device, just like AudioMixer.qml.
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    // Refresh the MPRIS playhead only while the drawer is open and playback is active.
    FrameAnimation {
        running: root.panelOpen && !!root.activePlayer && root.activePlayer.isPlaying
        onTriggered: {
            if (root.activePlayer)
                root.activePlayer.positionChanged()
        }
    }

    Item {
        id: drawer

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.panelOpen ? 500 : 0
        height: 220
        opacity: root.panelOpen ? 1 : 0
        scale: root.panelOpen ? 1 : 0.96
        focus: root.panelOpen
        clip: true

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

        RowLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            // Circular album artwork. ShaderEffectSource provides a stable alpha mask
            // to MultiEffect, keeping the artwork visible inside a true circle.
            Rectangle {
                id: albumDisc
                Layout.preferredWidth: 196
                Layout.preferredHeight: 196
                Layout.alignment: Qt.AlignVCenter
                radius: width / 2
                color: root.accentColor
                clip: true

                Image {
                    id: albumArt
                    anchors.fill: parent
                    source: root.activePlayer
                            ? String(root.activePlayer.trackArtUrl || "") : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    smooth: true
                    mipmap: true
                    visible: source.toString().length > 0 && status === Image.Ready
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: ShaderEffectSource {
                            width: albumArt.width
                            height: albumArt.height
                            sourceItem: Rectangle {
                                width: albumArt.width
                                height: albumArt.height
                                radius: width / 2
                                color: "white"
                                antialiasing: true
                            }
                            hideSource: true
                            live: true
                            smooth: true
                        }
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 0.08
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "♫"
                    visible: !albumArt.visible
                    color: root.panelColor
                    font.family: root.uiFont
                    font.pixelSize: 62
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    radius: 7
                    color: root.panelColor
                    border.width: 2
                    border.color: root.accentColor
                    z: 2
                }

                NumberAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 24000
                    loops: Animation.Infinite
                    running: root.panelOpen && !!root.activePlayer && root.activePlayer.isPlaying
                }
            }

            ColumnLayout {
                id: trackDetails
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                Text {
                    Layout.fillWidth: true
                    text: root.activePlayer ? (root.activePlayer.identity || "sources") : "sources"
                    color: root.mutedColor
                    font.family: root.uiFont
                    font.pixelSize: 9
                    font.italic: true
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.activePlayer ? (root.activePlayer.trackArtist || "Unknown artist") : "No player"
                    color: root.textColor
                    font.family: root.uiFont
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.activePlayer ? (root.activePlayer.trackTitle || "Nothing playing") : "Nothing playing"
                    color: root.textColor
                    font.family: root.uiFont
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 6

                    Text {
                        text: root.formatTime(root.activePlayer
                            ? (seekSlider.pressed
                                ? seekSlider.from + seekSlider.position * (seekSlider.to - seekSlider.from)
                                : root.activePlayer.position)
                            : 0)
                        color: root.mutedColor
                        font.family: root.uiFont
                        font.pixelSize: 8
                    }

                    Slider {
                        id: seekSlider
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        from: 0
                        to: root.activePlayer && root.activePlayer.length > 0 ? root.activePlayer.length : 1
                        live: false
                        enabled: !!root.activePlayer && root.activePlayer.canSeek && root.activePlayer.positionSupported
                        Binding {
                            target: seekSlider
                            property: "value"
                            value: root.activePlayer ? Math.max(0, Math.min(root.activePlayer.position, seekSlider.to)) : 0
                            when: !seekSlider.pressed
                        }
                        onPressedChanged: {
                            if (!pressed && root.activePlayer && root.activePlayer.canSeek && root.activePlayer.positionSupported) {
                                const targetPosition = from + position * (to - from)
                                root.activePlayer.position = Math.max(0, Math.min(targetPosition, to))
                            }
                        }

                        background: Rectangle {
                            x: seekSlider.leftPadding
                            y: seekSlider.topPadding + seekSlider.availableHeight / 2 - height / 2
                            width: seekSlider.availableWidth
                            height: 5
                            radius: 3
                            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)

                            Rectangle {
                                width: seekSlider.visualPosition * parent.width
                                height: parent.height
                                radius: 3
                                color: root.accentColor
                            }
                        }

                        handle: Rectangle {
                            x: seekSlider.leftPadding + seekSlider.visualPosition * (seekSlider.availableWidth - width)
                            y: seekSlider.topPadding + seekSlider.availableHeight / 2 - height / 2
                            width: 9
                            height: 9
                            radius: 5
                            color: root.textColor
                            border.width: 1
                            border.color: root.accentColor
                        }
                    }

                    Text {
                        text: root.formatTime(root.activePlayer ? root.activePlayer.length : 0)
                        color: root.mutedColor
                        font.family: root.uiFont
                        font.pixelSize: 8
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 1
                    spacing: 14

                    Button {
                        id: previousButton
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        padding: 0
                        flat: true
                        text: "󰒮"
                        enabled: !!root.activePlayer && root.activePlayer.canGoPrevious
                        font.family: root.uiFont
                        font.pixelSize: 17
                        background: Rectangle {
                            radius: width / 2
                            color: previousButton.hovered ? root.accentColor : root.controlColor
                            border.width: 1
                            border.color: root.accentColor
                        }
                        contentItem: Text {
                            text: previousButton.text
                            color: previousButton.hovered ? root.panelColor : root.accentColor
                            font: previousButton.font
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: root.activePlayer.previous()
                        ToolTip.visible: hovered
                        ToolTip.text: "Previous track"
                    }

                    Button {
                        id: playPauseButton
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        padding: 0
                        flat: true
                        text: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
                        enabled: !!root.activePlayer && root.activePlayer.canTogglePlaying
                        font.family: root.uiFont
                        font.pixelSize: 22
                        background: Rectangle {
                            radius: width / 2
                            color: playPauseButton.down ? Qt.darker(root.accentColor, 1.12) : root.accentColor
                        }
                        contentItem: Text {
                            text: playPauseButton.text
                            color: root.panelColor
                            font: playPauseButton.font
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: root.activePlayer.togglePlaying()
                        ToolTip.visible: hovered
                        ToolTip.text: root.activePlayer && root.activePlayer.isPlaying ? "Pause" : "Play"
                    }

                    Button {
                        id: nextButton
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        padding: 0
                        flat: true
                        text: "󰒭"
                        enabled: !!root.activePlayer && root.activePlayer.canGoNext
                        font.family: root.uiFont
                        font.pixelSize: 17
                        background: Rectangle {
                            radius: width / 2
                            color: nextButton.hovered ? root.accentColor : root.controlColor
                            border.width: 1
                            border.color: root.accentColor
                        }
                        contentItem: Text {
                            text: nextButton.text
                            color: nextButton.hovered ? root.panelColor : root.accentColor
                            font: nextButton.font
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: root.activePlayer.next()
                        ToolTip.visible: hovered
                        ToolTip.text: "Next track"
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 7

                    Text {
                        text: Pipewire.defaultAudioSink?.audio?.muted
                            || !Pipewire.defaultAudioSink?.audio
                            || Pipewire.defaultAudioSink.audio.volume <= 0.01
                            ? "󰖁" : "󰕾"
                        color: root.accentColor
                        font.family: root.uiFont
                        font.pixelSize: 13
                        verticalAlignment: Text.AlignVCenter
                    }

                    Slider {
                        id: volumeSlider
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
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
                            x: volumeSlider.leftPadding
                            y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                            width: volumeSlider.availableWidth
                            height: 4
                            radius: 2
                            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)

                            Rectangle {
                                width: volumeSlider.visualPosition * parent.width
                                height: parent.height
                                radius: 2
                                color: root.accentColor
                            }
                        }

                        handle: Rectangle {
                            x: volumeSlider.leftPadding + volumeSlider.visualPosition * (volumeSlider.availableWidth - width)
                            y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                            width: 8
                            height: 8
                            radius: 4
                            color: root.textColor
                            border.width: 1
                            border.color: root.accentColor
                        }
                    }

                    Text {
                        text: Pipewire.defaultAudioSink?.audio
                            ? Math.round(Pipewire.defaultAudioSink.audio.volume * 100) + "%" : "--"
                        color: root.mutedColor
                        font.family: root.uiFont
                        font.pixelSize: 8
                        horizontalAlignment: Text.AlignRight
                    }
                }

            }

        }
    }
}
