pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

Singleton {
    id: root

    readonly property int minimumSelectionSize: 8
    property bool active: false
    property var activeScreen: null
    property string currentAction: ""
    property var currentOptions: ({})
    property string pendingAction: ""
    property string pendingGeometry: ""
    property var pendingOptions: ({})
    property string resultStatus: "idle"
    property string resultGeometry: ""
    property string resultMode: "edit"
    property bool resultPointer: false
    property string resultFrame: ""
    property string resultScreen: ""
    property var resultScreenGeometry: ({})
    property string pendingMode: "edit"
    property bool pendingPointer: false
    property string pendingFrame: ""
    property string pendingScreen: ""
    property var pendingScreenGeometry: ({})

    // Region selection freezes every output before the overlay appears. The
    // PNGs stay in the runtime directory until the screenshot script has
    // cropped the selected frame and finished saving/copying it.
    property bool capturePending: false
    property bool captureReady: false
    property string captureDirectory: ""
    property var captureFrames: ({})
    property var captureOutputs: []

    // After a screenshot selection the frozen overlay stays on screen while
    // the screenshot script crops and saves. The script calls dismiss() when
    // it is done; the timeout only guards against a crashed script.
    property bool finishing: false
    property string finishingMode: "edit"
    // New screenshot scripts acknowledge the frozen finish before clearing the
    // result. Older scripts skip this, so clearResult() can hide the overlay
    // immediately instead of leaving them to capture it or wait for the guard
    // timeout.
    property bool finishingAck: false

    signal selectionAccepted(string action, string geometry, var options)
    signal selectionCancelled(string action)

    function begin(action, options) {
        if (root.active || root.capturePending || commitDelay.running || !action)
            return false;

        finishTimeout.stop();
        root.finishing = false;
        root.finishingMode = "edit";
        root.finishingAck = false;
        root.currentAction = String(action);
        root.currentOptions = options || {};
        root.activeScreen = null;
        root.resultStatus = "selecting";
        root.resultGeometry = "";
        root.resultMode = "edit";
        root.resultPointer = false;
        root.resultFrame = "";
        root.resultScreen = "";
        root.resultScreenGeometry = ({});
        root.removeCaptureDirectory();

        // Recording needs the live screen while the region is chosen; a frozen
        // preview would hide the motion the user is trying to record.
        if (root.currentAction === "record") {
            root.captureReady = true;
            root.active = true;
            return true;
        }

        root.captureDirectory = Paths.runtimeHome + "/region-select-" + Date.now();
        root.captureOutputs = [];
        const command = ["bash", Paths.captureScriptsDir + "/region_capture.sh", root.captureDirectory];
        for (const screen of Quickshell.screens) {
            const name = String(screen.name || "");
            if (name !== "")
                command.push(name);
        }
        if (command.length <= 3) {
            root.captureDirectory = "";
            root.captureReady = true;
            root.active = true;
            return true;
        }

        root.capturePending = true;
        root.captureReady = false;
        captureProcess.command = command;
        captureProcess.running = true;
        return true;
    }

    function clearResult() {
        root.resultStatus = "idle";
        root.activeScreen = null;
        root.resultGeometry = "";
        root.resultMode = "edit";
        root.resultPointer = false;
        root.resultFrame = "";
        root.resultScreen = "";
        root.resultScreenGeometry = ({});
        if (root.finishing && !root.finishingAck)
            root.dismiss();
    }

    function accept(targetScreen, x, y, width, height, mode, pointer) {
        if (!root.active || !targetScreen)
            return false;

        const localX = Math.round(x);
        const localY = Math.round(y);
        const selectedWidth = Math.round(width);
        const selectedHeight = Math.round(height);
        if (selectedWidth < root.minimumSelectionSize || selectedHeight < root.minimumSelectionSize)
            return false;

        const globalX = Math.round(targetScreen.x + localX);
        const globalY = Math.round(targetScreen.y + localY);
        const screenName = String(targetScreen.name || "");
        const requestedMode = String(mode || "edit");
        const nextMode = ["save", "copy", "edit"].includes(requestedMode) ? requestedMode : "edit";
        root.pendingAction = root.currentAction;
        root.pendingGeometry = selectedWidth + "x" + selectedHeight + "+" + globalX + "+" + globalY;
        root.pendingMode = nextMode;
        root.pendingPointer = pointer === true;
        root.pendingOptions = root.currentOptions;
        root.pendingFrame = root.captureFrames[screenName] || "";
        root.pendingScreen = screenName;
        root.pendingScreenGeometry = {
            "x": Math.round(targetScreen.x),
            "y": Math.round(targetScreen.y),
            "width": Math.round(targetScreen.width),
            "height": Math.round(targetScreen.height)
        };
        root.activeScreen = null;

        // Recording starts immediately; its overlay must not stay on screen.
        if (root.currentAction === "record") {
            root.active = false;
            commitDelay.restart();
            return true;
        }

        root.finishing = true;
        root.finishingMode = nextMode;
        root.finishingAck = false;
        finishTimeout.restart();
        commitDelay.restart();
        return true;
    }

    function ack() {
        if (!root.finishing)
            return false;
        root.finishingAck = true;
        return true;
    }

    function dismiss() {
        if (!root.finishing)
            return false;

        finishTimeout.stop();
        root.finishing = false;
        root.finishingMode = "edit";
        root.finishingAck = false;
        root.active = false;
        root.activeScreen = null;
        root.currentAction = "";
        root.currentOptions = {};
        root.removeCaptureDirectory();
        return true;
    }

    function cancel() {
        if (!root.active && !root.capturePending)
            return false;

        const action = root.currentAction;
        if (root.capturePending) {
            root.capturePending = false;
            if (captureProcess.running)
                captureProcess.running = false;
        }
        finishTimeout.stop();
        root.finishing = false;
        root.finishingMode = "edit";
        root.finishingAck = false;
        root.active = false;
        root.activeScreen = null;
        root.currentAction = "";
        root.currentOptions = {};
        root.resultStatus = "cancelled";
        root.resultGeometry = "";
        root.resultMode = "edit";
        root.resultPointer = false;
        root.resultFrame = "";
        root.resultScreen = "";
        root.resultScreenGeometry = ({});
        root.removeCaptureDirectory();
        root.selectionCancelled(action);
        return true;
    }

    function finishCapture() {
        if (!root.capturePending)
            return;

        root.capturePending = false;
        const frames = {};
        for (let index = 0; index < root.captureOutputs.length; ++index) {
            const name = String(root.captureOutputs[index] || "").trim();
            if (name !== "")
                frames[name] = root.captureDirectory + "/" + name + ".png";
        }
        root.captureFrames = frames;
        root.captureReady = true;
        root.active = true;
    }

    function removeCaptureDirectory() {
        const directory = root.captureDirectory;
        root.captureDirectory = "";
        root.captureFrames = {};
        root.captureReady = false;
        if (directory !== "")
            Quickshell.execDetached(["rm", "-rf", directory]);
    }

    Timer {
        id: commitDelay
        interval: 90
        repeat: false

        onTriggered: {
            const action = root.pendingAction;
            const geometry = root.pendingGeometry;
            const options = root.pendingOptions;
            const mode = root.pendingMode;
            const pointer = root.pendingPointer;
            const frame = root.pendingFrame;
            const screen = root.pendingScreen;
            const screenGeometry = root.pendingScreenGeometry;
            root.pendingAction = "";
            root.pendingGeometry = "";
            root.pendingOptions = {};
            root.pendingMode = "edit";
            root.pendingPointer = false;
            root.pendingFrame = "";
            root.pendingScreen = "";
            root.pendingScreenGeometry = ({});
            root.currentAction = "";
            root.currentOptions = {};
            root.resultStatus = "accepted";
            root.resultGeometry = geometry;
            root.resultMode = mode;
            root.resultPointer = pointer;
            root.resultFrame = frame;
            root.resultScreen = screen;
            root.resultScreenGeometry = screenGeometry;
            root.selectionAccepted(action, geometry, options);
        }
    }

    Timer {
        id: finishTimeout
        interval: 30000
        repeat: false

        onTriggered: root.dismiss()
    }

    Process {
        id: captureProcess

        onExited: Qt.callLater(() => root.finishCapture())
        stdout: SplitParser {
            onRead: line => {
                const name = String(line || "").trim();
                if (name === "")
                    return;
                const outputs = root.captureOutputs.slice();
                outputs.push(name);
                root.captureOutputs = outputs;
            }
        }
    }
}
