pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Common

Singleton {
    id: root

    property bool available: false
    property string profile: ""
    readonly property bool powerSaver: available && profile === "power-saver"
    readonly property bool busy: operation.length > 0 || sessionRequest.running
    readonly property string lastError: actionError || readError || sessionError
    property string actionError: ""
    property string readError: ""
    property string operation: ""
    property bool refreshPending: false
    property string sessionError: ""
    property bool desiredSaver: false
    property bool requestedSaver: false
    property bool sessionPolicyEnabled: false

    function initialize() {
        root.sessionPolicyEnabled = true;
        root.refresh();
    }

    function syncPowerSaving(enabled) {
        // Offscreen tooling and read-only service consumers must never change
        // the real desktop. AppShell explicitly enables the session policy.
        if (!root.sessionPolicyEnabled)
            return;
        root.desiredSaver = enabled;
        if (sessionRequest.running)
            return;
        root.requestedSaver = enabled;
        sessionRequest.command = ["python3", Paths.scriptPath("system", "power_saver_session.py"), enabled
                                  ? "apply" : "restore", "--state", Paths.stateHome
                                  + "/power-saver-session.json", "--brightness", "40"];
        sessionRequest.running = true;
    }

    function run(action, value) {
        root.operation = action;
        const args = ["busctl", "--system", "--timeout=10", "--json=short", action === "set" ? "set-property" :
                                                                                               "get-property",
                      "org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles",
                      "org.freedesktop.UPower.PowerProfiles", "ActiveProfile"];
        if (action === "set")
            args.push("s", value);
        request.command = args;
        request.running = true;
    }

    function refresh() {
        if (root.operation.length > 0) {
            root.refreshPending = true;
            return;
        }
        root.run("get", "");
    }

    function togglePowerSaver() {
        if (!root.available || root.busy)
            return;
        root.actionError = "";
        // This is a manual choice, independent of charging or battery state.
        root.run("set", root.powerSaver ? "balanced" : "power-saver");
    }

    function finish(error, output) {
        if (!root.operation)
            return;
        const action = root.operation;
        if (action === "get") {
            if (!error) {
                try {
                    const response = JSON.parse(output);
                    if (response.type !== "s" || ["power-saver", "balanced", "performance"].indexOf(
                                response.data) < 0)
                        throw new Error("Invalid ActiveProfile");
                    root.profile = response.data;
                } catch (_) {
                    error = qsTr("Invalid power mode response");
                }
            }
            root.available = !error;
            root.readError = error ? qsTr("Power modes unavailable: %1").arg(error) : "";
            if (!error && root.sessionPolicyEnabled)
                root.syncPowerSaving(root.powerSaver);
        } else {
            root.actionError = error ? qsTr("Power mode change failed: %1").arg(error) : "";
        }

        const refresh = root.refreshPending || action === "set";
        root.refreshPending = false;
        root.operation = "";
        if (refresh)
            Qt.callLater(root.refresh);
    }

    Component.onCompleted: refresh()

    // External profile changes update the toggle without a permanent polling loop.
    Connections {
        target: PowerProfiles

        function onProfileChanged() {
            root.refresh();
        }
    }

    Connections {
        target: Quickshell

        function onScreensChanged() {
            if (root.available)
                root.syncPowerSaving(root.powerSaver);
        }
    }

    Process {
        id: sessionRequest

        stdout: StdioCollector {
            id: sessionResponse
        }
        stderr: StdioCollector {
            id: sessionFailure
        }
        onExited: (exitCode, exitStatus) => {
            try {
                const result = JSON.parse(sessionResponse.text);
                if (result.schemaVersion !== 1 || !Array.isArray(result.errors))
                    throw new Error("Invalid power-saving response");
                if (exitStatus !== 0 || (exitCode !== 0 && result.errors.length === 0))
                    throw new Error(sessionFailure.text || "Power-saving helper failed");
                root.sessionError = result.errors.length > 0 ? qsTr("Power saving adjustments failed: %1").arg(
                                                                   result.errors.join("\n")) : "";
            } catch (error) {
                root.sessionError = qsTr("Power saving adjustments failed: %1").arg(String(error));
            }
            if (root.desiredSaver !== root.requestedSaver)
                Qt.callLater(() => root.syncPowerSaving(root.desiredSaver));
        }
    }

    Process {
        id: request

        stdout: StdioCollector {
            id: response
        }
        stderr: StdioCollector {
            id: failure
        }
        onExited: (exitCode, exitStatus) => {
            const error = exitCode === 0 && exitStatus === 0 ? "" : failure.text.trim() || qsTr(
                                                                   "Command exited with code %1").arg(
                                                                   exitCode);
            root.finish(error, response.text);
        }
    }

    Timer {
        interval: 15000
        running: root.operation.length > 0
        onTriggered: {
            request.running = false;
            root.finish(qsTr("Power mode request timed out"), "");
        }
    }
}
