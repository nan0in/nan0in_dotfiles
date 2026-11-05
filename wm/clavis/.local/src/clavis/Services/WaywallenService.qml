pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services

Singleton {
    id: root

    property var snapshot: ({})
    readonly property bool available: snapshot.available === true
    readonly property bool running: snapshot.running === true
    readonly property string title: String(snapshot.title || "")
    readonly property string previewPath: String(snapshot.previewPath || "")
    // Static wallpapers expose their original file so the transition overlay
    // can show a sharp old frame. Videos and project previews fall back to the
    // cached 512px preview.
    readonly property string transitionSourcePath: String(snapshot.transitionSource || snapshot.previewPath
                                                          || "")
    readonly property string previewError: snapshot.previewState === "unavailable" ? qsTr(
                                                                                         "This wallpaper has no readable preview; keeping the previous colors") :
                                                                                     ""
    property string actionError: ""
    readonly property string error: root.actionError || String(snapshot.error || "")

    // On capable daemons the display backend retains the outgoing GPU frame
    // before accepting the incoming one. This also covers manager selections,
    // playlists and automatic rotation, without a late QML screenshot overlay.
    property var nativeTransitionState: ({})
    readonly property bool nativeTransitions: root.nativeTransitionState.supported === true
                                              && root.nativeTransitionState.applied === true
    readonly property bool nativeSyncWanted: root.running && PersonalizationConfig.ready
                                             && PersonalizationConfig.desktopWallpaperBackend === "waywallen"
    property string nativeRequestKey: ""
    property string nativeVersion: ""
    property bool nativeSyncPending: false
    property double nativeRetryAfter: 0

    function syncNativeTransition() {
        if (!root.nativeSyncWanted || Date.now() < root.nativeRetryAfter)
            return;
        if (nativeSync.running) {
            root.nativeSyncPending = true;
            return;
        }
        const type = PersonalizationConfig.wallpaperTransitionType;
        const supportedType = ["none", "fade", "disc", "random"].indexOf(type) !== -1 ? type : "disc";
        const duration = Math.max(100, Math.min(10000, PersonalizationConfig.transitionDurationMs));
        const key = String(root.snapshot.version || "") + ":" + supportedType + ":" + duration;
        if (key === root.nativeRequestKey)
            return;
        root.nativeRequestKey = key;
        nativeSync.command = ["python3", Paths.scriptPath("system", "waywallen_transition.py"), "--type",
                              supportedType, "--duration", String(duration)];
        nativeSync.running = true;
    }

    onNativeSyncWantedChanged: if (root.nativeSyncWanted)
                                   nativeSyncDelay.restart()
    onSnapshotChanged: {
        const version = String(root.snapshot.version || "");
        if (version !== root.nativeVersion || !root.running) {
            root.nativeVersion = version;
            root.nativeRequestKey = "";
            root.nativeRetryAfter = 0;
            root.nativeTransitionState = ({});
        }
        if (root.nativeSyncWanted)
            nativeSyncDelay.restart();
    }
    onNativeTransitionsChanged: {
        if (root.nativeTransitions && WaywallenTransitionService.armed) {
            WaywallenTransitionService.cancelArm();
            if (!root.captureInProgress)
                root.dispatchPreparedCycle();
        }
    }

    // Emitted as soon as Waywallen reports a new CurrentWallpaperId. Consumers
    // must read transitionSourcePath before refresh() replaces the snapshot.
    signal wallpaperChanged

    property string observedWallpaperId: ""
    property bool readingWallpaperId: false

    // dbus-monitor prints property names and variant values on separate lines.
    // Deduplicate the actual ID, not an arbitrary 60 ms notification window.
    function readWatcherLine(line) {
        if (line.indexOf("CurrentWallpaperId") !== -1) {
            root.readingWallpaperId = true;
            return;
        }
        if (line.indexOf("signal ") === 0 || line.trim() === "}")
            root.readingWallpaperId = false;
        if (!root.readingWallpaperId)
            return;
        const match = line.match(/^\s*(?:variant\s+)?string "([^"]*)"\s*$/);
        if (!match)
            return;
        root.readingWallpaperId = false;
        const identifier = match[1];
        if (identifier === root.observedWallpaperId)
            return;
        root.observedWallpaperId = identifier;
        root.wallpaperChanged();
        root.refresh();
    }

    property bool probePending: false

    // Scenes and some projects have no preview image. Before a Clavis-driven
    // switch we grab each output, so the overlay still has the old frame to
    // cut away. The map is copied by WaywallenTransitionService at start.
    property var capturedTransitionSources: ({})
    property string pendingCycleAction: ""
    property var captureQueue: []
    property bool captureInProgress: false

    function refresh() {
        if (probe.running) {
            root.probePending = true;
            return;
        }
        root.probePending = false;
        probe.running = true;
    }

    property bool launchRequested: false

    function clearCapturedTransitionSources() {
        root.capturedTransitionSources = ({});
        root.captureQueue = [];
        captureTimeout.stop();
        captureExpiry.stop();
    }

    function firstCapturedTransitionSource() {
        const names = Object.keys(root.capturedTransitionSources);
        return names.length > 0 ? String(root.capturedTransitionSources[names[0]]) : "";
    }

    function startCycle(action) {
        const method = action === "next" ? "Next" : action === "previous" ? "Previous" : "";
        if (!root.running || method === "" || cycleProcess.running)
            return false;
        root.actionError = "";
        cycleProcess.command = ["busctl", "--user", "call", "org.waywallen.waywallen.Daemon",
                                "/org/waywallen/waywallen/Daemon", "org.waywallen.waywallen.Daemon1", method];
        WaywallenTransitionService.markSwitchRequested();
        cycleProcess.running = true;
        return true;
    }

    // Put the old frame on screen first, then switch. Without this, Waywallen
    // shows the next wallpaper immediately and the overlay makes it jump back
    // to the old one a moment later.
    function armCycle(action) {
        if (action === "")
            return false;
        // Assign before arm(): a fast surface/error callback must still own
        // the pending action. The rendered-frame barrier dispatches it once.
        root.pendingCycleAction = action;
        if (WaywallenTransitionService.arm())
            return true;
        root.pendingCycleAction = "";
        return root.startCycle(action);
    }

    function cycle(action) {
        const method = action === "next" ? "Next" : action === "previous" ? "Previous" : "";
        if (!root.running || method === "" || cycleProcess.running || captureProcess.running
                || root.pendingCycleAction !== "" || WaywallenTransitionService.active)
            return false;
        root.actionError = "";
        // Start from a clean map so a stale screenshot from an earlier cycle
        // can never be used for a static-image wallpaper.
        root.clearCapturedTransitionSources();
        // Exactly one animation owner: never put a Clavis reveal on top of a
        // native grow/fade (including when native transitions are set to none).
        if (root.nativeTransitions)
            return root.startCycle(action);
        if (root.snapshot.previewSource !== "image" && PersonalizationConfig.wallpaperTransitionType
                !== "none" && PersonalizationConfig.transitionDurationMs > 0) {
            for (let index = 0; index < Quickshell.screens.length; index += 1) {
                const screen = Quickshell.screens[index];
                const path = Paths.runtimeHome + "/waywallen-transition-" + screen.name + ".png";
                root.capturedTransitionSources[screen.name] = path;
                root.captureQueue.push(["grim", "-o", screen.name, path]);
            }
            if (root.captureQueue.length > 0) {
                root.pendingCycleAction = action;
                root.captureInProgress = true;
                captureProcess.command = root.captureQueue.shift();
                captureProcess.running = true;
                captureTimeout.restart();
                return true;
            }
        }
        return root.armCycle(action);
    }

    function ensureRunning() {
        if (!root.available)
            return false;
        root.actionError = "";
        if (root.running) {
            root.resume();
        } else if (!root.launchRequested) {
            root.launchRequested = ApplicationService.launchCommand([String(root.snapshot.command),
                                                                     "--no-ui"]);
            launchTimeout.restart();
        }
        return true;
    }

    function resume() {
        // The power-saving policy owns playback while it is active. Keep
        // backend selection and shell reloads from restarting animations.
        if (PowerProfileService.powerSaver)
            return;
        if (root.running && !resumeProcess.running) {
            resumeProcess.running = true;
        }
    }

    function reconcileSelection() {
        if (PersonalizationConfig.ready && PersonalizationConfig.desktopWallpaperBackend === "waywallen") {
            root.ensureRunning();
            if (PowerProfileService.available)
                PowerProfileService.syncPowerSaving(PowerProfileService.powerSaver);
        }
    }

    onAvailableChanged: root.reconcileSelection()
    onRunningChanged: {
        if (root.running) {
            root.launchRequested = false;
            launchTimeout.stop();
            if (PersonalizationConfig.desktopWallpaperBackend === "waywallen")
                root.resume();
            if (PowerProfileService.available)
                PowerProfileService.syncPowerSaving(PowerProfileService.powerSaver);
        }
    }

    Connections {
        target: PersonalizationConfig
        function onReadyChanged() {
            root.reconcileSelection();
            nativeSyncDelay.restart();
        }
        function onWallpaperTransitionTypeChanged() {
            nativeSyncDelay.restart();
        }
        function onTransitionDurationMsChanged() {
            nativeSyncDelay.restart();
        }
        function onDesktopWallpaperBackendChanged() {
            root.reconcileSelection();
        }
    }

    readonly property bool watchWanted: PersonalizationConfig.desktopWallpaperBackend === "waywallen"
                                        && root.running

    function updateWatcher() {
        if (root.watchWanted) {
            if (!watcher.running)
                watcher.running = true;
        } else if (watcher.running) {
            watcher.running = false;
        }
    }

    onWatchWantedChanged: root.updateWatcher()

    function openManager() {
        if (root.available && root.snapshot.command)
            ApplicationService.launchCommand([String(root.snapshot.command)]);
    }

    Component.onCompleted: {
        root.refresh();
        root.updateWatcher();
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    Connections {
        target: WaywallenTransitionService

        function onOverlayReady() {
            root.dispatchPreparedCycle();
        }

        function onPreparationFailed() {
            // Image/load/frame timeout: switch directly, never add the old
            // frame afterwards when the late property notification arrives.
            root.dispatchPreparedCycle();
        }
    }

    function dispatchPreparedCycle() {
        const action = root.pendingCycleAction;
        root.pendingCycleAction = "";
        if (action !== "" && !root.startCycle(action))
            WaywallenTransitionService.cancelArm();
    }

    Timer {
        id: watcherRestart
        interval: 500
        repeat: false
        onTriggered: if (root.watchWanted)
                         watcher.running = true
    }

    // dbus-monitor is filtered to Waywallen's PropertiesChanged signal so the
    // shell does not parse unrelated session-bus traffic. The daemon emits the
    // same property more than once; readWatcherLine compares its value.
    Process {
        id: watcher
        command: ["dbus-monitor", "--session",
            "type='signal',sender='org.waywallen.waywallen.Daemon',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',path='/org/waywallen/waywallen/Daemon'"]
        stdout: SplitParser {
            onRead: line => {
                root.readWatcherLine(line);
            }
        }
        onExited: {
            if (root.watchWanted)
                watcherRestart.restart();
        }
    }

    Timer {
        id: launchTimeout
        interval: 8000
        onTriggered: {
            root.launchRequested = false;
            root.refresh();
        }
    }

    Process {
        id: resumeProcess
        command: ["busctl", "--user", "call", "org.waywallen.waywallen.Daemon",
            "/org/waywallen/waywallen/Daemon", "org.waywallen.waywallen.Daemon1", "Resume"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0)
                root.actionError = qsTr("Could not resume Waywallen wallpaper");
        }
    }

    Process {
        id: captureProcess
        onExited: (exitCode, exitStatus) => {
            // A timeout already consumed this action; a late capture exit
            // must not arm another cover or send another Next/Previous.
            if (!root.captureInProgress)
                return;
            if (exitCode !== 0 || exitStatus !== 0) {
                // grim failed; arm with the cached preview if there is one so
                // the switch still transitions instead of flashing the new
                // wallpaper first.
                root.captureInProgress = false;
                root.clearCapturedTransitionSources();
                const action = root.pendingCycleAction;
                root.pendingCycleAction = "";
                if (action !== "")
                    root.armCycle(action);
                return;
            }
            if (root.captureQueue.length > 0) {
                captureProcess.command = root.captureQueue.shift();
                captureProcess.running = true;
                return;
            }
            root.captureInProgress = false;
            captureTimeout.stop();
            captureExpiry.restart();
            const action = root.pendingCycleAction;
            root.pendingCycleAction = "";
            if (action !== "")
                root.armCycle(action);
        }
    }

    Timer {
        id: captureTimeout
        interval: 2000
        repeat: false
        onTriggered: {
            // Stop the writer before reusing its screenshot paths. onExited
            // ignores this generation after pendingCycleAction is consumed.
            root.captureInProgress = false;
            captureProcess.running = false;
            root.clearCapturedTransitionSources();
            const action = root.pendingCycleAction;
            root.pendingCycleAction = "";
            if (action !== "")
                root.armCycle(action);
        }
    }

    // Last-resort cleanup for a captured map that was never copied by
    // WaywallenTransitionService (for example when the transition is disabled
    // between capture and arm).
    Timer {
        id: captureExpiry
        interval: 10000
        repeat: false
        onTriggered: root.clearCapturedTransitionSources()
    }

    Process {
        id: cycleProcess
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0) {
                root.actionError = qsTr("Could not change Waywallen wallpaper");
                root.clearCapturedTransitionSources();
                WaywallenTransitionService.cancelArm();
            } else {
                // Next/Previous returns after Waywallen has applied its first
                // frame. begin() is idempotent if the watcher got there first.
                WaywallenTransitionService.begin();
            }
            root.refresh();
        }
    }

    Timer {
        id: nativeSyncDelay
        interval: 150
        onTriggered: root.syncNativeTransition()
    }

    Process {
        id: nativeSync
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(this.text);
                    if (result.schemaVersion !== 1)
                        throw new Error("Unsupported Waywallen transition schema");
                    root.nativeTransitionState = result;
                    if (result.error) {
                        root.actionError = String(result.error);
                        root.nativeRequestKey = "";
                        root.nativeRetryAfter = Date.now() + 30000;
                    }
                } catch (error) {
                    root.nativeRequestKey = "";
                    root.nativeRetryAfter = Date.now() + 30000;
                    root.actionError = String(error);
                }
            }
        }
        onExited: {
            root.refresh();
            if (root.nativeSyncPending) {
                root.nativeSyncPending = false;
                nativeSyncDelay.restart();
            }
        }
    }

    Process {
        id: probe
        command: ["python3", Paths.scriptPath("system", "waywallen_status.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(this.text);
                    if (result.schemaVersion !== 1)
                        throw new Error("Unsupported Waywallen bridge schema");
                    if (root.observedWallpaperId === "")
                        root.observedWallpaperId = String(result.wallpaperId || "");
                    root.snapshot = result;
                } catch (error) {
                    root.snapshot = {
                        error: qsTr("Could not read Waywallen status")
                    };
                }
            }
        }
        onExited: {
            if (root.probePending)
                Qt.callLater(root.refresh);
        }
    }
}
