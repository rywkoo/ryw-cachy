
import Quickshell
import QtQuick

// The optional modules/bar panel is intentionally not loaded by this shell.
import "modules/notifications" as NotificationModule
import "modules/audio" as AudioModule
import "modules/wallchange" as WallchangeModule
import "modules/connectivity" as ConnectivityModule
import "modules/screenshot" as ScreenshotModule
import "modules/power" as PowerModule
import "modules/musicplayer" as MusicPlayerModule

ShellRoot {
    id: root

    // Feature switches
    readonly property bool enableNotifications: true
    readonly property bool enableAudioMixer: true
    readonly property bool enableWallchange: true
    readonly property bool enableConnectivity: true
    readonly property bool enableScreenshot: true
    readonly property bool enablePower: true
    readonly property bool enableMusicPlayer: true

    LazyLoader {
        active: root.enableNotifications
        component: Component { NotificationModule.NotificationCenter {} }
    }

    LazyLoader {
        active: root.enableAudioMixer
        component: Component { AudioModule.AudioMixer {} }
    }

    LazyLoader {
        active: root.enableWallchange
        component: Component { WallchangeModule.Wallchange {} }
    }

    LazyLoader {
        active: root.enableConnectivity
        component: Component { ConnectivityModule.Connectivity {} }
    }

    LazyLoader {
        active: root.enableScreenshot
        component: Component { ScreenshotModule.Screenshot {} }
    }

    LazyLoader {
        active: root.enablePower
        component: Component { PowerModule.Power {} }
    }

    LazyLoader {
        active: root.enableMusicPlayer
        component: Component { MusicPlayerModule.MusicPlayer {} }
    }
}
