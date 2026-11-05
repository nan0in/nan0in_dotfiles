pragma Singleton

import QtQuick
import Quickshell
import qs.Services

// Waywallen draws its wallpaper in a compositor-owned surface, so Clavis
// cannot crossfade two images the way the Quickshell backend does. Instead this
// service drives a temporary Background-layer overlay that shows the old
// wallpaper and cuts it away with the same disc/fade shaders and the same
// custom Bézier curve. The transparent hole reveals Waywallen's live surface.
Singleton {
    id: root

    property bool active: false
    property bool armed: false
    property bool playing: false
    property bool prepared: false
    property bool switchRequested: false
    property var expectedScreens: []
    property var presentedScreens: ({})

    signal overlayReady
    signal preparationFailed
    property string fromSource: ""
    property string transition: "disc"
    property real progress: 0
    property int token: 0
    property real discCenterX: 0.5
    property real discCenterY: 0.5
    property int durationMs: 1000
    property int easingType: Easing.BezierSpline
    property var bezierCurve: [0.43, 1.19, 1, 0.4, 1, 1]
    property var screenSources: ({})

    readonly property bool overlayWanted: root.active && root.fromSource !== ""
    readonly property bool usesDisc: root.transition === "disc"

    function chooseTransition() {
        let type = PersonalizationConfig.wallpaperTransitionType;
        if (type === "random") {
            const supported = ["disc", "fade"].filter(value
                                                      => PersonalizationConfig.includedTransitions.indexOf(
                                                             value) !== -1);
            type = supported.length > 0 ? supported[Math.floor(Math.random() * supported.length)] : "disc";
        }
        return type === "fade" ? "fade" : "disc";
    }

    function easingTypeFor(mode) {
        switch (mode) {
        case "linear":
            return Easing.Linear;
        case "quad":
            return Easing.InOutQuad;
        case "cubic":
            return Easing.InOutCubic;
        case "quart":
            return Easing.InOutQuart;
        case "quint":
            return Easing.InOutQuint;
        case "sine":
            return Easing.InOutSine;
        case "expo":
            return Easing.InOutExpo;
        case "circ":
            return Easing.InOutCirc;
        case "customBezier":
        default:
            return Easing.BezierSpline;
        }
    }

    // Arm the overlay without starting the reveal. WaywallenService calls this
    // before Next/Previous, so the old frame already covers the screen when the
    // live surface changes. The animation begins only after the change is
    // reported or the successful Next/Previous call has returned.
    function arm(source) {
        if (WaywallenService.nativeTransitions || root.active
                || PersonalizationConfig.wallpaperTransitionType === "none"
                || PersonalizationConfig.transitionDurationMs <= 0)
            return false;

        const requested = source !== undefined ? String(source) : root.defaultSource();
        if (requested === "")
            return false;

        root.expectedScreens = Quickshell.screens.map(screen => String(screen.name));
        if (root.expectedScreens.length === 0)
            return false;
        root.prepared = false;
        root.switchRequested = false;
        root.presentedScreens = ({});
        root.screenSources = WaywallenService.capturedTransitionSources;
        WaywallenService.clearCapturedTransitionSources();
        root.fromSource = requested;
        root.transition = root.chooseTransition();
        root.durationMs = Math.max(1, PersonalizationConfig.transitionDurationMs);
        root.easingType = root.easingTypeFor(PersonalizationConfig.transitionEasingMode);
        root.bezierCurve = PersonalizationConfig.transitionEasingMode === "customBezier"
                ? PersonalizationConfig.transitionBezierCurve : [0, 0, 1, 1, 1, 1];
        root.discCenterX = Math.random();
        root.discCenterY = Math.random();
        root.progress = 0;
        root.armed = true;
        root.playing = false;
        root.token += 1;
        root.active = true;
        fallbackTimer.stop();
        prepareTimeout.restart();
        return true;
    }

    // Each output acknowledges a decoded image and submitted opaque frames.
    // A fixed timer cannot tell whether an asynchronous Image or layer surface
    // is ready, especially with two outputs or a cold image cache.
    function surfacePresented(screenName, generation) {
        if (!root.armed || root.prepared || generation !== root.token || root.expectedScreens.indexOf(
                    screenName) === -1)
            return;
        root.presentedScreens[screenName] = true;
        if (!root.expectedScreens.every(name => root.presentedScreens[name] === true))
            return;
        prepareTimeout.stop();
        root.prepared = true;
        root.overlayReady();
    }

    function surfaceFailed(generation) {
        if (!root.armed || generation !== root.token)
            return;
        root.finish();
        root.preparationFailed();
    }

    function markSwitchRequested() {
        if (!root.armed || !root.prepared)
            return;
        root.switchRequested = true;
        armTimeout.restart();
    }

    function begin() {
        if (!root.armed || !root.prepared || !root.switchRequested || root.playing)
            return;
        root.armed = false;
        root.playing = true;
        armTimeout.stop();
        fallbackTimer.restart();
        progressAnimation.restart();
    }

    function cancelArm() {
        if (root.armed && !root.playing)
            root.finish();
    }

    // A notification received after the live wallpaper changed must never
    // create an old-image overlay. Only reveal an already prepared local cycle.
    // In particular, duplicate/late D-Bus signals cannot replay the transition.
    function start() {
        root.begin();
    }

    // Manual fixture entry point: still waits for the real rendered surfaces.
    function startWithSource(source) {
        if (root.arm(source))
            root.autoBegin = true;
    }

    property bool autoBegin: false
    onOverlayReady: {
        if (root.autoBegin) {
            root.markSwitchRequested();
            root.begin();
        }
    }

    function defaultSource() {
        // A fresh screenshot is sharper than the 512px video/scene cache and
        // is the only old frame for scenes without a preview.
        return WaywallenService.firstCapturedTransitionSource() || WaywallenService.transitionSourcePath
                || WaywallenService.previewPath;
    }

    function sourceForScreen(name) {
        const key = String(name);
        return root.screenSources[key] !== undefined ? String(root.screenSources[key]) : root.fromSource;
    }

    function finish() {
        fallbackTimer.stop();
        armTimeout.stop();
        prepareTimeout.stop();
        progressAnimation.stop();
        root.active = false;
        root.armed = false;
        root.playing = false;
        root.prepared = false;
        root.switchRequested = false;
        root.autoBegin = false;
        root.expectedScreens = [];
        root.presentedScreens = ({});
        root.fromSource = "";
        root.screenSources = ({});
        root.progress = 0;
    }

    Connections {
        target: WaywallenService

        function onWallpaperChanged() {
            root.start();
        }
    }

    // One clock drives all outputs. Per-output NumberAnimations used to race
    // on the same progress property and could reset another output's reveal.
    NumberAnimation {
        id: progressAnimation
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.durationMs
        easing.type: root.easingType
        easing.bezierCurve: root.bezierCurve
        onFinished: root.finish()
    }

    Timer {
        id: prepareTimeout
        interval: 3000
        repeat: false
        onTriggered: root.surfaceFailed(root.token)
    }

    Timer {
        id: armTimeout
        interval: 10000
        repeat: false
        // A slow/failed backend must not leave a permanent cover. Never start
        // a reveal just because a timer expired before the backend was ready.
        onTriggered: root.cancelArm()
    }

    Timer {
        id: fallbackTimer
        interval: root.durationMs + 600
        repeat: false
        onTriggered: root.finish()
    }
}
