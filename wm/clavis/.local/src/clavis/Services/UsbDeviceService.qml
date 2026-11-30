pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

Singleton {
    id: root

    property var devices: []
    property bool ready: false

    function initialize() {
        watcher.running = true;
    }

    Process {
        id: watcher
        command: ["python3", Paths.systemScriptsDir + "/usb_devices.py"]
        stdout: SplitParser {
            onRead: line => {
                const update = JSON.parse(line);
                root.devices = update.devices;
                root.ready = true;
                if (update.added.length)
                    NotificationManager.addLocal(qsTr("USB device connected"), update.added.join(", "));
            }
        }
        onExited: {
            root.devices = [];
            root.ready = false;
            retry.start();
        }
    }

    Timer {
        id: retry
        interval: 5000
        onTriggered: root.initialize()
    }
}
