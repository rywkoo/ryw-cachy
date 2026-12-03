
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// Centered wallpaper carousel. Uses Quickshell Process objects directly;
// SDDM is intentionally not modified.
PanelWindow {
    id: root

    // The panel exists only while opening, open, or closing.
    visible: false
    color: "transparent"
    implicitHeight: 310
    exclusiveZone: 0
    focusable: visible

    // Full-width layer surface; the 710px drawer itself is centered inside it.
    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: 8
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "wallchange"

    property bool panelOpen: false
    property string currentStdout: ""
    property string currentStderr: ""

    function openPanel() {
        closeTimer.stop()
        openTimer.stop()

        if (visible && panelOpen)
            return

        panelOpen = false
        visible = true
        openTimer.restart()
    }

    function closePanel() {
        openTimer.stop()

        if (!visible)
            return

        carouselAnimation.stop()
        changingSelection = false
        pendingWallpaper = ""
        // Cancel an in-progress slide without committing its pending selection.
        carouselPosition = 0
        queuedSteps = 0
        wheelRemainder = 0
        queuedMoveTimer.stop()

        panelOpen = false
        closeTimer.restart()
    }

    function togglePanel() {
        if (visible)
            closePanel()
        else
            openPanel()
    }

    readonly property int selectedIndex: {
        const index = wallpaperFiles.indexOf(selectedWallpaper)
        return index >= 0 ? index : 0
    }

    function previewPath(offset) {
        if (wallpaperFiles.length === 0)
            return ""

        const count = wallpaperFiles.length
        const index = (selectedIndex + offset + count) % count
        return wallpaperFiles[index]
    }

    function rebuildPreviewCards() {
        const count = wallpaperFiles.length
        const center = selectedIndex
        const previousCards = previewCards
        const cards = []

        if (count === 0) {
            previewCards = []
            return
        }

        for (let slot = -2; slot <= 2; slot++) {
            const index = (center + slot + count) % count
            const path = wallpaperFiles[index]
            const previous = previousCards[slot + 2]

            // Preserve readiness only when this same persistent Image delegate
            // still owns the same source. Changed sources must load before sliding.
            const ready = previous && previous.path === path
                ? previous.ready : false

            cards.push({ slot: slot, path: path, ready: ready })
        }

        previewCards = cards
    }

    function setPreviewReady(cardId, ready) {
        if (cardId < 0 || cardId >= previewCards.length)
            return

        const cards = previewCards.map((card, index) => ({
            slot: card.slot,
            path: card.path,
            ready: index === cardId ? ready : card.ready
        }))
        previewCards = cards
    }

    function moveSelection(offset) {
        if (applying || wallpaperFiles.length < 2)
            return

        const direction = offset > 0 ? 1 : -1

        // Queue quick wheel/keyboard input; never interrupt a running slide.
        if (changingSelection) {
            queuedSteps = Math.max(-4, Math.min(4, queuedSteps + direction))
            return
        }

        const nextPath = previewPath(direction)
        if (!nextPath || nextPath === selectedWallpaper)
            return

        const incoming = previewCards.find(card => card.slot === direction * 2)
        if (!incoming || !incoming.ready) {
            queuedSteps = Math.max(-4, Math.min(4, queuedSteps + direction))
            queuedMoveTimer.restart()
            return
        }

        pendingWallpaper = nextPath
        carouselDirection = direction
        changingSelection = true
        carouselAnimation.start()
    }

    Timer {
        id: openTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.visible) {
                root.panelOpen = true
                panelContent.forceActiveFocus()
            }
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

    Timer {
        id: queuedMoveTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!root.panelOpen || root.applying || root.queuedSteps === 0)
                return

            const direction = root.queuedSteps > 0 ? 1 : -1
            const incoming = root.previewCards.find(card => card.slot === direction * 2)

            if (!incoming || !incoming.ready) {
                queuedMoveTimer.restart()
                return
            }

            root.queuedSteps -= direction
            root.moveSelection(direction)
        }
    }

    // Move the existing preview textures between slots. Slot geometry and
    // texture sizes stay fixed; only transforms and the rounded mask move.
    SequentialAnimation {
        id: carouselAnimation

        NumberAnimation {
            target: root
            property: "carouselPosition"
            to: root.carouselDirection
            duration: 340
            easing.type: Easing.InOutCubic
        }

        ScriptAction {
            script: {
                const count = root.wallpaperFiles.length
                const direction = root.carouselDirection

                if (count > 1) {
                    const oldIndex = root.selectedIndex
                    const nextIndex = (oldIndex + direction + count) % count
                    const nextPath = root.wallpaperFiles[nextIndex]
                    const cards = root.previewCards.map(card => ({
                        slot: card.slot - direction,
                        path: card.path,
                        ready: card.ready
                    }))

                    // Recycle only the card that has moved beyond the viewport.
                    // All four overlapping cards retain their original paths,
                    // so their decoded images are not requested again.
                    const recycledSlot = direction > 0 ? -3 : 3
                    const newFarIndex = (nextIndex + direction * 2 + count) % count

                    for (let i = 0; i < cards.length; i++) {
                        if (cards[i].slot === recycledSlot) {
                            cards[i].slot = direction > 0 ? 2 : -2
                            const recycledPath = root.wallpaperFiles[newFarIndex]
                            // If a short circular list maps back to the same file,
                            // keep its ready state instead of waiting for a source
                            // change that will never happen.
                            if (cards[i].path !== recycledPath)
                                cards[i].ready = false
                            cards[i].path = recycledPath
                            break
                        }
                    }

                    root.selectedWallpaper = nextPath
                    root.previewCards = cards
                }

                root.carouselPosition = 0
                root.pendingWallpaper = ""
                root.changingSelection = false

                if (root.queuedSteps !== 0)
                    queuedMoveTimer.restart()
            }
        }
    }

    GlobalShortcut {
        name: "wallchange-toggle"
        description: "Open or close the wallchange wallpaper drawer"
        onPressed: root.togglePanel()
    }

    IpcHandler {
        target: "wallchange"

        function toggle(): void { root.togglePanel() }
        function open(): void { root.openPanel() }
        function close(): void { root.closePanel() }
        function refresh(): void { root.refreshWallpapers() }
    }

    property color walBackground: "#202127"
    property color walForeground: "#e6e6e9"
    property color walAccent: "#8ab4f8"
    property color walHover: "#f38ba8"
    property color walMuted: "#a1a3ad"

    readonly property color walSurface: Qt.lighter(walBackground, 1.12)
    readonly property color walBorder: Qt.lighter(walBackground, 1.28)

    readonly property string home: Quickshell.env("HOME")
    readonly property string wallpaperDir: home + "/Pictures/wallpaper"
    readonly property string rofiImageDir: home + "/.config/rofi/image"
    readonly property string rofiBackground: rofiImageDir + "/background.jpg"
    readonly property string hyprlockConf: home + "/.config/hypr/hyprlock.conf"
    readonly property string hyprlockImage: home + "/.config/hypr/hyprlock/image/image.jpg"
    readonly property string cavaConfig: home + "/.config/cava/config"
    readonly property string walColorsPath: home + "/.cache/wal/colors.json"

    property var wallpaperFiles: []
    property var palette: []
    property string errorText: ""
    property string selectedWallpaper: ""
    property string pendingWallpaper: ""
    property int carouselDirection: 1
    property var previewCards: []
    property int queuedSteps: 0
    property real wheelRemainder: 0
    property real carouselPosition: 0
    property bool changingSelection: false
    property bool applying: false
    property var jobs: []
    property int jobIndex: 0

    function notify(title, message) {
        notifyProcess.command = ["notify-send", title, message]
        notifyProcess.running = true
    }

    function refreshWallpapers() {
        listProcess.command = [
            "find", wallpaperDir, "-maxdepth", "1", "-type", "f",
            "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
            "-o", "-iname", "*.png", "-o", "-iname", "*.webp", ")", "-print"
        ]

        listProcess.running = true
    }

    function refreshPalette() {
        paletteProcess.command = ["cat", walColorsPath]
        paletteProcess.running = true
    }

    function onPaletteLoaded(jsonText) {
        try {
            const data = JSON.parse(jsonText)
            const result = []

            for (let i = 0; i < 16; i++) {
                const key = "color" + i

                if (data.colors && data.colors[key])
                    result.push({ name: key, value: data.colors[key] })
            }

            palette = result

            if (data.special && data.special.background)
                walBackground = data.special.background

            if (data.special && data.special.foreground)
                walForeground = data.special.foreground

            if (data.colors && data.colors.color6)
                walAccent = data.colors.color6

            if (data.colors && data.colors.color1)
                walHover = data.colors.color1

            if (data.colors && data.colors.color4)
                walMuted = data.colors.color4

            // At Quickshell startup, restore the last Pywal border colors.
            // During wallpaper changes, the queued job below applies them.
            if (!applying) {
                hyprlandColorProcess.command = hyprlandColorCommand(data)
                hyprlandColorProcess.running = true
            }
        } catch (e) {
            console.warn("Could not parse Pywal palette:", e)
        }
    }

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    // Hyprland 0.57 uses Lua configuration. Apply border colors through
    // `hyprctl eval` instead of editing the removed appearance.conf file.
    function hyprlandColorCommand(data) {
        const colors = data.colors || ({})

        const hex = (value, fallback) => {
            const candidate = String(value || fallback)
            return /^#[0-9a-fA-F]{6}$/.test(candidate)
                ? candidate.slice(1)
                : fallback.slice(1)
        }

        const rgba = (index, alpha) =>
            "rgba(" + hex(colors["color" + index], "#000000") + alpha + ")"

        const active1 = rgba(1, "ee")
        const active3 = rgba(3, "ee")
        const inactive4 = rgba(4, "aa")
        const inactive2 = rgba(2, "aa")

        const lua = [
            "hl.config({",
            "    general = {",
            "        col = {",
            "            active_border = { colors = {" +
                JSON.stringify(active1) + ", " + JSON.stringify(active3) +
                "}, angle = 45 },",
            "            inactive_border = { colors = {" +
                JSON.stringify(inactive4) + ", " + JSON.stringify(inactive2) +
                "}, angle = 45 },",
            "        }",
            "    }",
            "})"
        ].join("\n")

        return ["hyprctl", "eval", lua]
    }

    function addJob(label, command, optional) {
        jobs.push({
            label: label,
            command: command,
            optional: optional === true
        })
    }

    function makeJobs(path) {
        jobs = []
        jobIndex = 0
        selectedWallpaper = path
        errorText = ""

        // Stop Waybar before changing desktop colors.
        addJob("Stop Waybar", ["pkill", "-x", "waybar"], true)

        // Set the wallpaper with a transition.
        addJob("Set wallpaper", [
            "awww", "img", path,
            "--transition-type", "grow",
            "--transition-pos", "0.5,0.99"
        ])

        // Generate Rofi background.
        addJob("Create Rofi image directory", [
            "mkdir", "-p", rofiImageDir
        ])

        addJob("Generate Rofi background", [
            "convert", path,
            "-resize", "1920x1080^",
            "-gravity", "center",
            "-crop", "1920x700+0-100",
            "+repage", rofiBackground
        ])

        // Generate Pywal colors.
        addJob("Generate Pywal colors", [
            "wal", "-i", path,
            "--saturate", "0.8",
            "-n"
        ])

        // Stop SwayNC before reloading.
        addJob("Stop SwayNC", ["pkill", "swaync"], true)
        addJob("Allow desktop reload to settle", ["sleep", "1"])

        // Generate Hyprlock wallpaper.
        addJob("Create Hyprlock image directory", [
            "mkdir", "-p",
            home + "/.config/hypr/hyprlock/image"
        ])

        addJob("Generate Hyprlock image", [
            "convert", path,
            "-resize", "1920x1080!",
            "-gravity", "center",
            "-crop", "1920x1080+0+0",
            "+repage", hyprlockImage
        ])

        // Read generated Pywal colors for configuration updates.
        addJob("Read generated Pywal colors", ["cat", walColorsPath])

        addJob("Allow Hyprland reload to settle", ["sleep", "2"])

        // Restart Waybar only if it is not already running.
        // Keep a log in case Waybar fails to start.
        addJob("Restart Waybar", [
            "sh", "-c",
            "pgrep -x waybar >/dev/null || (setsid waybar >/tmp/waybar-wallchange.log 2>&1 </dev/null &)"
        ])

        // Restart SwayNC.
        addJob("Restart SwayNC", [
            "sh", "-c",
            "swaync >/dev/null 2>&1 &"
        ], true)

        // Reload Cava colors.
        addJob("Reload Cava colors", [
            "pkill", "-SIGUSR1", "cava"
        ], true)

        addJob("Finish", ["true"])

        applying = true
        runNext()
    }

    function appendColorJobs(jsonText) {
        let data

        try {
            data = JSON.parse(jsonText)
        } catch (e) {
            abortApply("Could not parse " + walColorsPath + ": " + e)
            return false
        }

        const colors = data.colors || ({})
        const special = data.special || ({})
        const c = []

        for (let i = 0; i < 8; i++)
            c.push(colors["color" + i] || "#000000")

        const fg = special.foreground || "#ffffff"
        const bg = special.background || "#000000"

        const cava = `[general]
framerate = 60
autosens = 1
sensitivity = 100
bars = 0
bar_width = 2
bar_spacing = 1
lower_cutoff_freq = 50
higher_cutoff_freq = 10000
sleep_timer = 0

[input]
method = pulse
source = auto

[output]
method = noncurses
channels = stereo
orientation = bottom
synchronized_sync = 1
xaxis = none
show_idle_bar_heads = 1

[color]
background = "${bg}"
foreground = "${fg}"
gradient = 1
gradient_color_1 = "${c[0]}"
gradient_color_2 = "${c[1]}"
gradient_color_3 = "${c[2]}"
gradient_color_4 = "${c[3]}"
gradient_color_5 = "${c[4]}"
gradient_color_6 = "${c[5]}"
gradient_color_7 = "${c[6]}"
gradient_color_8 = "${c[7]}"

[smoothing]
noise_reduction = 77
`

        const writeCava =
            "cat > " + shellQuote(cavaConfig) +
            " <<'WALLCHANGE_CAVA'\n" +
            cava +
            "WALLCHANGE_CAVA"

        addJob("Write Cava configuration", [
            "sh", "-c", writeCava
        ])

        const rgba = (hex, alpha) => {
            const h = hex.replace("#", "")

            return "rgba(" +
                parseInt(h.slice(0, 2), 16) + ", " +
                parseInt(h.slice(2, 4), 16) + ", " +
                parseInt(h.slice(4, 6), 16) + ", " +
                alpha + ")"
        }

        const edits = [
            ["outer_color", rgba(bg, "0.0")],
            ["inner_color", rgba(bg, "0.36")],
            ["font_color", rgba(fg, "0.9")],
            ["check_color", rgba(c[2], "1.0")]
        ]

        for (let i = 0; i < edits.length; i++) {
            addJob("Update Hyprlock " + edits[i][0], [
                "sed", "-i", "-E",
                "s|^[[:space:]]*" + edits[i][0] +
                "[[:space:]]*=.*|    " +
                edits[i][0] + " = " + edits[i][1] + "|",
                hyprlockConf
            ])
        }

        addJob("Save Hyprlock background path", [
            "sh", "-c",
            "tmp=" + shellQuote(hyprlockConf + ".tmp") +
            " && awk -v newpath=" + shellQuote(hyprlockImage) +
            " 'BEGIN { in_block=0 } /^background[[:space:]]*[{]/ { in_block=1 } /^[[:space:]]*[}]/ { if (in_block) in_block=0 } { if (in_block && $1==\"path\" && $2==\"=\") print \"    path = \" newpath; else print $0 }' " +
            shellQuote(hyprlockConf) +
            " > \"$tmp\" && cat \"$tmp\" > " +
            shellQuote(hyprlockConf) +
            " && rm -f \"$tmp\""
        ])

        addJob("Update Hyprlock placeholder", [
            "sed", "-i", "-E",
            "s|^[[:space:]]*placeholder_text[[:space:]]*=.*|    placeholder_text = <b><span foreground=\"" +
            "#" + fg + "\">password...</span></b>|",
            hyprlockConf
        ])

        // Update active/inactive borders through Hyprland's Lua evaluator.
        // This replaces the obsolete appearance.conf sed edits.
        addJob("Update Hyprland borders", hyprlandColorCommand(data))

        return true
    }

    function runNext() {
        if (!applying)
            return

        if (jobIndex >= jobs.length) {
            applying = false
    
            notify(
                "Wallpaper Applied",
                selectedWallpaper.split("/").pop() +
                " - desktop components synchronized."
            )

            return
        }

        const job = jobs[jobIndex]

        currentStdout = ""
        currentStderr = ""

        runner.command = job.command
        runner.running = true
    }

    function handleExit(code) {
        const job = jobs[jobIndex]

        if (!job)
            return

        if (job.label === "Generate Pywal colors" && code === 0)
            refreshPalette()

        if (job.label === "Read generated Pywal colors" && code === 0) {
            if (!appendColorJobs(currentStdout))
                return

            jobs.splice(jobIndex, 1, {
                label: "Palette loaded",
                command: ["true"],
                optional: false
            })

            const start = jobIndex + 1
            const inserted = jobs.splice(start, jobs.length - start)

            const colorJobs = inserted.filter(j =>
                j.label.startsWith("Write Cava") ||
                j.label.startsWith("Update Hyprlock") ||
                j.label === "Save Hyprlock background path" ||
                j.label === "Update Hyprland borders"
            )

            const otherJobs = inserted.filter(j => !colorJobs.includes(j))

            jobs.splice(start, 0, ...colorJobs, ...otherJobs)
        } else if (code !== 0 && !job.optional) {
            abortApply(
                job.label + " failed (exit code " + code + ").\n" +
                currentStderr
            )

            return
        }

        jobIndex++
        runNext()
    }

    function abortApply(message) {
        applying = false
        errorText = message || "A command failed."

        notify("Wallpaper Error", errorText)
    }

    function applyWallpaper(path) {
        if (applying || !path)
            return

        const selectedAt = wallpaperFiles.indexOf(path)
        const selectionChanged = selectedWallpaper !== path

        if (selectedAt < 0) {
            wallpaperFiles = [path, ...wallpaperFiles]
            selectedWallpaper = path
            rebuildPreviewCards()
        } else if (selectionChanged) {
            selectedWallpaper = path
            rebuildPreviewCards()
        }

        // Applying the center selection must not invalidate the five already
        // decoded preview images; otherwise the next slide waits forever for
        // Image.Ready events that will not fire for unchanged source URLs.
        carouselPosition = 0
        pendingWallpaper = ""
        queuedSteps = 0
        changingSelection = false
        makeJobs(path)
    }

    Process {
        id: listProcess
        command: []

        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim()
                const files = raw.length ? raw.split("\n").sort() : []
                const previousFiles = root.wallpaperFiles
                const sameFiles = files.length === previousFiles.length
                    && files.every((path, index) => path === previousFiles[index])
                const keepSelection = root.selectedWallpaper
                    && files.includes(root.selectedWallpaper)

                root.wallpaperFiles = files

                if (!keepSelection)
                    root.selectedWallpaper = files.length > 0 ? files[0] : ""

                // A no-op refresh must leave the existing Image delegates intact.
                // Rebuild only when the file set or selected item actually changed.
                if (!sameFiles || !keepSelection) {
                    root.rebuildPreviewCards()
                    root.carouselPosition = 0
                    root.pendingWallpaper = ""
                    root.queuedSteps = 0
                    root.changingSelection = false
                }

            }
        }

        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) console.warn(text)
        }
    }

    Process {
        id: paletteProcess
        command: ["cat", root.walColorsPath]

        stdout: StdioCollector {
            onStreamFinished: root.onPaletteLoaded(text)
        }

        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) console.warn(text)
        }
    }

    StdioCollector {
        id: runnerOutput
        onStreamFinished: root.currentStdout = text
    }

    StdioCollector {
        id: runnerError
        onStreamFinished: root.currentStderr = text
    }

    Process {
        id: runner
        command: []
        stdout: runnerOutput
        stderr: runnerError
        onExited: (exitCode, exitStatus) => root.handleExit(exitCode)
    }

    Process {
        id: hyprlandColorProcess
        command: []

        stdout: StdioCollector {}

        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) console.warn("Hyprland color update:", text.trim())
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("Hyprland border color update failed with exit code", exitCode)
        }
    }

    Process {
        id: notifyProcess
        command: []
    }

    Component.onCompleted: {
        refreshWallpapers()
        refreshPalette()
    }

    Item {
        id: panelContent

        anchors.fill: parent
        focus: root.panelOpen

        Keys.onEscapePressed: root.closePanel()
        Keys.onLeftPressed: root.moveSelection(-1)
        Keys.onRightPressed: root.moveSelection(1)
        Keys.onReturnPressed: {
            if (root.wallpaperFiles.length > 0 && !root.applying && !root.changingSelection)
                root.applyWallpaper(root.selectedWallpaper)
        }
        Keys.onEnterPressed: {
            if (root.wallpaperFiles.length > 0 && !root.applying && !root.changingSelection)
                root.applyWallpaper(root.selectedWallpaper)
        }

        Rectangle {
            id: drawer

            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter

            width: root.panelOpen ? 710 : 0
            height: 310
            radius: 24
            antialiasing: true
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

            // Header.
            Text {
                x: 22
                y: 16
                text: "Wallpaper"
                color: root.walForeground
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                verticalAlignment: Text.AlignVCenter
            }

            Button {
                id: refreshButton
                x: 626
                y: 12
                width: 30
                height: 30
                padding: 0
                text: "↻"
                enabled: !root.applying && !root.changingSelection
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 17

                background: Rectangle {
                    radius: 15
                    antialiasing: true
                    color: refreshButton.down
                        ? root.walAccent
                        : (refreshButton.hovered ? root.walSurface : "transparent")
                    border.width: refreshButton.hovered ? 1 : 0
                    border.color: root.walBorder
                }

                contentItem: Text {
                    text: refreshButton.text
                    color: refreshButton.down ? root.walBackground : root.walMuted
                    font: refreshButton.font
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: root.refreshWallpapers()
            }

            Button {
                id: closeButton
                x: 668
                y: 12
                width: 30
                height: 30
                padding: 0
                text: "×"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 21

                background: Rectangle {
                    radius: 15
                    antialiasing: true
                    color: closeButton.down
                        ? root.walAccent
                        : (closeButton.hovered ? root.walSurface : "transparent")
                    border.width: closeButton.hovered ? 1 : 0
                    border.color: root.walBorder
                }

                contentItem: Text {
                    text: closeButton.text
                    color: closeButton.hovered ? root.walForeground : root.walMuted
                    font: closeButton.font
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                onClicked: root.closePanel()
            }

            // Five persistent image slots. Their QML Image sources stay stable
            // during each slide; only the off-screen recycled slot gets a new path.
            // Each image is masked with the rounded MultiEffect setup from the
            // earlier working design, while the source/slot rotation stays seamless.
            Repeater {
                model: [0, 1, 2, 3, 4]

                delegate: Item {
                    id: previewCard

                    required property int modelData
                    readonly property int cardId: modelData
                    readonly property var cardData: root.previewCards.length > cardId
                        ? root.previewCards[cardId] : null
                    readonly property int slot: cardData ? cardData.slot : cardId - 2
                    readonly property string imagePath: cardData ? cardData.path : ""
                    readonly property real relativeIndex: slot - root.carouselPosition
                    readonly property real distance: Math.abs(relativeIndex)
                    readonly property real sideProgress: Math.min(1, distance)
                    readonly property real visualWidth: 410 - sideProgress * 256
                    readonly property real visualHeight: 190 - sideProgress * 50
                    readonly property real visualX: (410 - visualWidth) / 2
                    readonly property real visualY: (190 - visualHeight) / 2

                    // Fixed viewport keeps the mask/effect texture stable.
                    width: 410
                    height: 190
                    x: 355 + relativeIndex * 260 - width / 2
                    y: 66

                    // Z-order changes at transition boundaries, not every frame.
                    z: root.changingSelection
                        ? (slot === root.carouselDirection ? 130
                            : (slot === 0 ? 120
                                : (slot === -root.carouselDirection ? 110
                                    : 100 - Math.abs(slot))))
                        : (slot === 0 ? 100 : 80 - Math.abs(slot))

                    opacity: distance < 0.5
                        ? 1
                        : Math.max(0, (1.8 - distance) / 0.8 * 0.78)
                    visible: root.wallpaperFiles.length > 0

                    Item {
                        id: imageLayer
                        anchors.fill: parent
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: roundedMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 0.08
                        }

                        Image {
                            id: wallpaperImage
                            x: previewCard.visualX
                            y: previewCard.visualY
                            width: previewCard.visualWidth
                            height: previewCard.visualHeight
                            source: previewCard.imagePath.length
                                ? "file://" + previewCard.imagePath : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            sourceSize: Qt.size(820, 380)
                            onStatusChanged: root.setPreviewReady(
                                previewCard.cardId,
                                status === Image.Ready || status === Image.Error
                            )
                        }
                    }

                    // Use the earlier rounded alpha-mask method; unlike clip:true,
                    // this masks the actual image texture at the corner pixels.
                    Item {
                        id: roundedMask
                        width: 410
                        height: 190
                        visible: false
                        layer.enabled: true

                        Rectangle {
                            x: previewCard.visualX
                            y: previewCard.visualY
                            width: previewCard.visualWidth
                            height: previewCard.visualHeight
                            radius: 20
                            antialiasing: true
                            color: "white"
                        }
                    }

                    Rectangle {
                        x: previewCard.visualX
                        y: previewCard.visualY
                        width: previewCard.visualWidth
                        height: previewCard.visualHeight
                        radius: 20
                        antialiasing: true
                        color: "transparent"
                        border.color: root.walBorder
                        border.width: 1
                    }

                    MouseArea {
                        x: previewCard.visualX
                        y: previewCard.visualY
                        width: previewCard.visualWidth
                        height: previewCard.visualHeight
                        enabled: !root.applying && !root.changingSelection && previewCard.distance < 1.5
                        cursorShape: Qt.PointingHandCursor

                        onClicked: {
                            if (previewCard.distance < 0.5)
                                root.applyWallpaper(root.selectedWallpaper)
                            else
                                root.moveSelection(previewCard.relativeIndex < 0 ? -1 : 1)
                        }
                    }
                }
            }

            // Wheel navigation does not interfere with clicks on the cards.
            WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

                onWheel: (event) => {
                    const delta = event.angleDelta.y !== 0
                        ? event.angleDelta.y : event.pixelDelta.y
                    const threshold = event.angleDelta.y !== 0 ? 120 : 42

                    if (delta !== 0) {
                        root.wheelRemainder += delta
                        const steps = Math.min(4, Math.floor(Math.abs(root.wheelRemainder) / threshold))

                        if (steps > 0) {
                            const direction = root.wheelRemainder > 0 ? -1 : 1
                            for (let i = 0; i < steps; i++)
                                root.moveSelection(direction)
                            root.wheelRemainder -= (root.wheelRemainder > 0 ? 1 : -1) * threshold * steps
                        }
                    }

                    event.accepted = true
                }
            }

            // Empty-state preview when no wallpaper files are available.
            Rectangle {
                x: 150
                y: 66
                width: 410
                height: 190
                radius: 23
                antialiasing: true
                color: root.walSurface
                border.color: root.walBorder
                border.width: 1
                visible: root.wallpaperFiles.length === 0

                Label {
                    anchors.centerIn: parent
                    text: "No wallpapers found"
                    color: root.walForeground
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                }
            }

            // Filename for the wallpaper currently in the center.
            Label {
                x: 150
                y: 259
                width: 410
                height: 18
                opacity: root.changingSelection ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 130 } }
                text: root.selectedWallpaper.length
                    ? root.selectedWallpaper.split("/").pop()
                    : ""
                color: root.walForeground
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideMiddle
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                spacing: 7
                visible: root.applying || root.errorText.length > 0

                BusyIndicator {
                    running: root.applying
                    visible: root.applying
                    width: 15
                    height: 15
                }

                Label {
                    visible: root.errorText.length > 0
                    text: "Wallpaper update failed"
                    color: root.walHover
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 9
                    anchors.verticalCenter: parent.verticalCenter
                }

                Button {
                    visible: root.errorText.length > 0
                    text: "!"
                    flat: true
                    onClicked: errorDialog.open()
                }
            }
        }
    }

    Dialog {
        id: errorDialog

        title: "Wallpaper update error"
        modal: true
        width: Math.min(400, root.implicitWidth - 30)
        standardButtons: Dialog.Ok

        background: Rectangle {
            color: root.walBackground
            radius: 12
            border.width: 0
        }

        contentItem: ScrollView {
            implicitHeight: Math.min(errorLabel.implicitHeight + 12, 300)

            Label {
                id: errorLabel

                width: errorDialog.width - 40
                text: root.errorText
                color: root.walForeground

                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }
        }
    }
}
