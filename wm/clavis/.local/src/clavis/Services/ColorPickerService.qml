pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Clavis.Niri
import qs.Common
import qs.Services

Singleton {
    id: root

    // The picker freezes one output, then samples that PNG while the pointer
    // moves. Keeping the sampler alive avoids spawning grim for every pixel.
    readonly property string phaseIdle: "idle"
    readonly property string phaseCapturing: "capturing"
    readonly property string phaseReady: "ready"
    readonly property string phasePicked: "picked"

    property string targetScreenName: ""
    property string phase: root.phaseIdle
    readonly property bool active: root.phase !== root.phaseIdle
    readonly property bool ready: root.phase === root.phaseReady || root.phase === root.phasePicked
    readonly property bool picked: root.phase === root.phasePicked
    readonly property var targetScreen: {
        const name = root.targetScreenName;
        if (name === "")
            return null;
        const screens = Quickshell.screens;
        for (let index = 0; index < screens.length; ++index) {
            if (String(screens[index].name) === name)
                return screens[index];
        }
        return null;
    }

    property string screenshotPath: ""
    property string screenshotUrl: ""
    property int imageWidth: 0
    property int imageHeight: 0

    property real pointerX: 0
    property real pointerY: 0
    property bool pointerValid: false
    property int pointerImageX: 0
    property int pointerImageY: 0

    property var currentColor: ({
                                    "hex": "#000000",
                                    "r": 0,
                                    "g": 0,
                                    "b": 0,
                                    "rgb": "rgb(0, 0, 0)"
                                })
    property int sampledX: -1
    property int sampledY: -1
    property bool samplerReady: false
    property bool samplePending: false
    property int requestedX: -1
    property int requestedY: -1
    property int sentX: -1
    property int sentY: -1
    property var pickTarget: null
    property var pickedColor: ({})

    property string statusMessage: ""
    property string lastError: ""
    property string copyLabel: ""
    property var pendingCopy: null

    function open(screen) {
        if (root.active)
            return "BUSY";

        const requested = screen && screen.name ? String(screen.name) : String(Niri.currentOutput || "");
        const screenName = requested !== "" ? requested : Quickshell.screens.length > 0 ? String(
                                                                                              Quickshell.screens[0].name) :
                                                                                          "";
        if (screenName === "")
            return "UNAVAILABLE";
        let knownScreen = false;
        for (let index = 0; index < Quickshell.screens.length; ++index) {
            if (String(Quickshell.screens[index].name) === screenName) {
                knownScreen = true;
                break;
            }
        }
        if (!knownScreen)
            return "UNAVAILABLE";

        root.reset();
        root.targetScreenName = screenName;
        root.phase = root.phaseCapturing;
        captureDelay.restart();
        return "CAPTURING";
    }

    function close() {
        if (!root.active)
            return "CLOSED";

        root.phase = root.phaseIdle;
        captureDelay.stop();
        if (grimProcess.running)
            grimProcess.running = false;
        if (sampler.running)
            sampler.running = false;
        samplerReady = false;
        samplePending = false;
        pickTarget = null;
        pendingCopy = null;
        pointerValid = false;
        const path = root.screenshotPath;
        Qt.callLater(() => {
            root.screenshotPath = "";
            root.screenshotUrl = "";
            root.imageWidth = 0;
            root.imageHeight = 0;
            root.targetScreenName = "";
            root.pickedColor = {};
            root.statusMessage = "";
            if (path !== "")
                Quickshell.execDetached(["rm", "-f", path]);
        });
        return "CLOSED";
    }

    function cancel() {
        return root.close();
    }

    function reset() {
        root.screenshotPath = "";
        root.screenshotUrl = "";
        root.imageWidth = 0;
        root.imageHeight = 0;
        root.samplerReady = false;
        root.samplePending = false;
        root.requestedX = -1;
        root.requestedY = -1;
        root.sentX = -1;
        root.sentY = -1;
        root.sampledX = -1;
        root.sampledY = -1;
        root.pickTarget = null;
        root.pickedColor = {};
        root.pendingCopy = null;
        root.pointerValid = false;
        root.statusMessage = "";
        root.lastError = "";
        root.currentColor = {
            "hex": "#000000",
            "r": 0,
            "g": 0,
            "b": 0,
            "rgb": "rgb(0, 0, 0)"
        };
    }

    function screenLogicalSize() {
        const screen = root.targetScreen;
        if (!screen || screen.width <= 0 || screen.height <= 0)
            return null;
        return {
            "width": screen.width,
            "height": screen.height
        };
    }

    function imagePoint(logicalX, logicalY) {
        const size = root.screenLogicalSize();
        if (!size || root.imageWidth <= 0 || root.imageHeight <= 0)
            return null;
        const x = Math.max(0, Math.min(root.imageWidth - 1, Math.floor(logicalX * root.imageWidth
                                                                       / size.width)));


        const y = Math.max(0, Math.min(root.imageHeight - 1, Math.floor(logicalY * root.imageHeight
                                                                        / size.height)));
        return {
            "x": x,
            "y": y
        };
    }

    function setPointer(logicalX, logicalY, requestNow = true) {
        if (!root.ready)
            return;

        root.pointerX = Math.max(0, logicalX);
        root.pointerY = Math.max(0, logicalY);
        root.pointerValid = true;
        const point = root.imagePoint(root.pointerX, root.pointerY);
        if (!point)
            return;
        root.pointerImageX = point.x;
        root.pointerImageY = point.y;
        if (requestNow && !root.picked)
            root.requestSample(point.x, point.y);
    }

    function requestSample(x, y) {
        if (!root.samplerReady)
            return;
        root.requestedX = x;
        root.requestedY = y;
        if (!root.samplePending)
            root.sendSample();
    }

    function sendSample() {
        if (root.requestedX < 0 || root.requestedY < 0 || !sampler.running)
            return;
        root.sentX = root.requestedX;
        root.sentY = root.requestedY;
        root.samplePending = true;
        sampler.write(root.sentX + " " + root.sentY + "\n");
    }

    function colorFromChannels(red, green, blue) {
        return {
            "hex": "#" + root.channel(red) + root.channel(green) + root.channel(blue),
            "r": red,
            "g": green,
            "b": blue,
            "rgb": "rgb(" + red + ", " + green + ", " + blue + ")"
        };
    }

    function channel(value) {
        return Math.max(0, Math.min(255, value)).toString(16).padStart(2, "0");
    }

    function handleSampleLine(line) {
        const text = String(line || "").trim();
        if (text === "")
            return;
        if (text.startsWith("SIZE ")) {
            const parts = text.split(/\s+/);
            if (parts.length >= 3) {
                root.imageWidth = Number(parts[1]) || 0;
                root.imageHeight = Number(parts[2]) || 0;
            }
            root.samplerReady = root.imageWidth > 0 && root.imageHeight > 0;
            if (root.samplerReady) {
                const size = root.screenLogicalSize();
                if (size) {
                    root.pointerX = size.width / 2;
                    root.pointerY = size.height / 2;
                    root.pointerValid = true;
                    root.setPointer(root.pointerX, root.pointerY);
                }
            }
            return;
        }
        if (text.startsWith("RGB ")) {
            const parts = text.split(/\s+/);
            if (parts.length < 4)
                return;
            const red = Number(parts[1]);
            const green = Number(parts[2]);
            const blue = Number(parts[3]);
            if (![red, green, blue].every(value => Number.isFinite(value)))
                return;
            root.sampledX = root.sentX;
            root.sampledY = root.sentY;
            root.currentColor = root.colorFromChannels(red, green, blue);
            root.samplePending = false;
            if (root.pickTarget && root.sentX === root.pickTarget.x && root.sentY === root.pickTarget.y)
                root.finishPick();
            else if (root.requestedX !== root.sentX || root.requestedY !== root.sentY)
                root.sendSample();
            return;
        }
        if (text.startsWith("ERR ")) {
            root.fail(text.substring(4));
        }
    }

    function pick() {
        if (!root.ready || root.picked || !root.samplerReady)
            return "NOT_READY";
        if (!root.pointerValid)
            return "NO_POINTER";

        root.pickTarget = {
            "x": root.pointerImageX,
            "y": root.pointerImageY
        };
        if (!root.samplePending && root.sampledX === root.pointerImageX && root.sampledY
                === root.pointerImageY)

            root.finishPick();
        else
            root.requestSample(root.pointerImageX, root.pointerImageY);
        return "PICKING";
    }

    function finishPick() {
        root.pickTarget = null;
        root.pickedColor = {
            "hex": root.currentColor.hex,
            "r": root.currentColor.r,
            "g": root.currentColor.g,
            "b": root.currentColor.b,
            "rgb": root.currentColor.rgb
        };
        root.phase = root.phasePicked;
        if (sampler.running)
            sampler.running = false;
        root.samplerReady = false;
        root.copyText(root.pickedColor.hex, "HEX");
    }

    function copyText(value, label) {
        if (!value)
            return;
        if (copier.running) {
            root.pendingCopy = {
                "value": value,
                "label": label
            };
            return;
        }
        root.copyLabel = label;
        copier.command = ["wl-copy", "--", value];
        copier.running = true;
    }

    function fail(message) {
        root.lastError = String(message || "");
        root.phase = root.phaseIdle;
        captureDelay.stop();
        if (sampler.running)
            sampler.running = false;
        samplerReady = false;
        NotificationManager.addLocal(qsTr("Color picker"), root.lastError !== "" ? root.lastError : qsTr(
                                                                                       "Unable to capture the screen"),
                                     "");
        Qt.callLater(() => {
            root.screenshotPath = "";
            root.screenshotUrl = "";
            root.targetScreenName = "";
        });
    }

    Timer {
        id: captureDelay

        interval: 420
        repeat: false
        onTriggered: {
            const path = Paths.runtimeHome + "/color-picker-" + Date.now() + ".png";
            root.screenshotPath = path;
            grimProcess.command = ["grim", "-o", root.targetScreenName, "-t", "png", path];
            grimProcess.running = true;
        }
    }

    Process {
        id: grimProcess

        onExited: (exitCode, exitStatus) => {
            if (root.phase !== root.phaseCapturing)
                return;
            if (exitCode !== 0 || exitStatus !== 0) {
                const detail = String(grimError.text || "").trim();
                root.fail(detail !== "" ? qsTr("Unable to capture the screen: %1").arg(detail) : qsTr(
                                              "Unable to capture the screen"));
                return;
            }
            root.screenshotUrl = Paths.fileUrl(root.screenshotPath);
            root.phase = root.phaseReady;
            sampler.command = ["python3", Paths.captureScriptsDir + "/color_sampler.py", root.screenshotPath];
            sampler.running = true;
        }

        stderr: StdioCollector {
            id: grimError
        }
    }

    Process {
        id: sampler

        stdinEnabled: true
        onExited: (exitCode, exitStatus) => {
            if (root.phase === root.phaseReady && root.screenshotUrl !== "")
                root.fail(qsTr("The color sampler stopped unexpectedly"));
        }
        stdout: SplitParser {
            onRead: line => root.handleSampleLine(line)
        }
    }

    Process {
        id: copier

        onExited: (exitCode, exitStatus) => {
            const label = root.copyLabel;
            if (exitCode === 0 && exitStatus === 0)
                root.statusMessage = qsTr("%1 copied to clipboard").arg(label);
            else
                root.statusMessage = qsTr("Could not copy %1").arg(label);
            if (root.pendingCopy) {
                const next = root.pendingCopy;
                root.pendingCopy = null;
                Qt.callLater(() => root.copyText(next.value, next.label));
            }
        }
    }
}
