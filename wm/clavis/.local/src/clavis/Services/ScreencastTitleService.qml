pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Clavis.Niri

Singleton {
    id: root

    property bool supported: false
    property var windowIds: [0]
    property var windowSnapshots: ({})

    function refreshWindows() {
        const windows = Niri.searchWindows("");
        const ids = [0].concat(windows.map(window => window.id)).sort((a, b) => a - b);
        // Focus/state-only events must not reset the Variants model or title UI.
        if (ids.length !== root.windowIds.length || ids.some((id, index) => id !== root.windowIds[index]))
            root.windowIds = ids;
        const snapshots = {};
        for (const window of windows) {
            snapshots[window.id] = {
                id: window.id,
                title: window.title,
                appId: window.appId,
                appName: window.appName,
                iconPath: window.iconPath
            };
        }
        if (JSON.stringify(snapshots) !== JSON.stringify(root.windowSnapshots))
            root.windowSnapshots = snapshots;
    }

    function checkCompositor() {
        root.supported = false;
        if (Niri.connected)
            versionQuery.running = true;
    }

    Component.onCompleted: {
        root.refreshWindows();
        root.checkCompositor();
    }

    Connections {
        target: Niri

        function onWindowsChanged() {
            root.refreshWindows();
        }

        function onConnectedChanged() {
            root.refreshWindows();
            root.checkCompositor();
        }
    }

    Process {
        id: versionQuery

        command: ["niri", "msg", "-j", "version"]
        stdout: StdioCollector {
            id: response
        }
        onExited: code => {
            root.supported = false;
            if (code !== 0 || !Niri.connected)
                return;
            try {
                const data = JSON.parse(response.text);
                const version = typeof data === "string" ? data : data.compositor;
                root.supported = typeof version === "string" && version.includes("capture-title-2");
            } catch (_) {}
        }
    }
}
