import QtQuick
import Quickshell

// Preserve the Wayland lock owner instead of rebuilding it on file changes.
Binding {
    required property bool locked

    target: Quickshell
    property: "watchFiles"
    value: false
    when: locked
    restoreMode: Binding.RestoreBindingOrValue
}
