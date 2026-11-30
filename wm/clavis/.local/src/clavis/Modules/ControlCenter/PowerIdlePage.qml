pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Services
import qs.Widgets.common

StyledFlickable {
    id: root

    readonly property var timeoutPresetsSeconds: [60, 120, 300, 600, 900, 1800, 3600, 7200]
    readonly property var snoozePresetMinutes: [15, 30, 60, 120, 240, 480]

    function formatTimeout(seconds) {
        const value = Math.max(0, Number(seconds || 0));
        if (value < 60)
            return qsTr("%n second(s)", "", Math.round(value));
        const minutes = value / 60;
        if (Math.abs(minutes - Math.round(minutes)) < 0.001)
            return qsTr("%n minute(s)", "", Math.round(minutes));
        return qsTr("%1 minutes").arg(minutes.toFixed(1));
    }

    function timeoutOptions(currentSeconds) {
        const values = root.timeoutPresetsSeconds.slice();
        const current = Math.max(0, Number(currentSeconds || 0));
        if (current > 0 && values.indexOf(current) === -1)
            values.push(current);
        values.sort((a, b) => a - b);
        return values.map(value => {
            return {
                "seconds": value,
                "label": root.formatTimeout(value)
            };
        });
    }

    function snoozeOptions() {
        return root.snoozePresetMinutes.map(minutes => {
            return {
                "minutes": minutes,
                "label": qsTr("%n minute(s)", "", minutes)
            };
        });
    }

    function snoozeForMinutes(minutes) {
        IdleService.setSnoozeUntil(Date.now() + Number(minutes) * 60000);
    }

    function snoozeLabel(deadline) {
        return Qt.formatDateTime(new Date(deadline), "yyyy-MM-dd HH:mm");
    }

    function stageSummary(enabled, timeout) {
        return enabled ? root.formatTimeout(timeout) : qsTr("Disabled");
    }

    function configureStage(name, enabled) {
        IdleService.configureStage(name, enabled, IdleService[name + "Timeout"], IdleService[name
                                                                                             + "RespectInhibitors"]);
    }

    function configureTimeout(name, seconds) {
        IdleService.configureStage(name, IdleService[name + "Enabled"], Number(seconds), IdleService[name
                                                                                                     + "RespectInhibitors"]);

    }

    function keepAwakeSupportingText() {
        if (!IdleService.keepAwake)
            return qsTr("Lock, screen-off and sleep follow the timers below");
        if (IdleService.snoozeActive)
            return qsTr("Scheduled until %1").arg(root.snoozeLabel(IdleService.snoozeUntil));
        return qsTr("Until switched off");
    }

    function closeChildWindows() {
        lockTimeout.closeMenu();
        displayTimeout.closeMenu();
        suspendTimeout.closeMenu();
        dimTimeout.closeMenu();
        snoozePicker.closeMenu();
    }

    clip: true
    contentWidth: width
    contentHeight: contentColumn.implicitHeight + Metrics.pageMargin * 2

    ColumnLayout {
        id: contentColumn

        width: Math.min(640, Math.max(0, root.width - Metrics.pageMargin * 2))
        x: Math.max(Metrics.pageMargin, (root.width - width) / 2)
        y: Metrics.pageMargin
        spacing: Metrics.spacingL

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: IdleService.lastError.length > 0
            tone: "error"
            message: IdleService.lastError
        }

        SettingsSection {
            id: keepAwakeSection

            Layout.fillWidth: true
            flat: true
            title: keepAwakeAnchor.title
            iconName: "coffee"

            SettingsSearchAnchor {
                id: keepAwakeAnchor

                target: keepAwakeSection
                declaration:
                    '{"id":"general.power-idle.section.keep-awake","route":"general.power-idle","title":"Keep awake","context":"PowerIdlePage","icon":"coffee","aliases":["caffeine","inhibit","sleep"]}'
            }

            SettingsRow {
                Layout.fillWidth: true
                iconName: "coffee"
                title: qsTr("Keep awake")
                supportingText: root.keepAwakeSupportingText()

                trailing: StyledSwitch {
                    checked: IdleService.keepAwake
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Keep awake")
                    onToggled: {
                        if (checked) {
                            IdleService.snoozeUntilTomorrow();
                        } else {
                            IdleService.setInhibited(false);
                            IdleService.clearSnooze();
                        }
                    }
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                title: qsTr("Keep awake for")

                trailing: SearchSelectMenuField {
                    id: snoozePicker

                    Layout.preferredWidth: 180
                    options: root.snoozeOptions()
                    value: ""
                    placeholder: qsTr("Choose duration")
                    textRole: "label"
                    valueRole: "minutes"
                    closeOnAccept: true
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Keep awake for")
                    onAccepted: value => root.snoozeForMinutes(value)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.spacingS

                ActionButton {
                    text: qsTr("Until tomorrow")
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Keep awake until tomorrow")
                    onClicked: IdleService.snoozeUntilTomorrow()
                }

                ActionButton {
                    text: qsTr("Until switched off")
                    enabled: IdleService.policyReady && !IdleService.inhibited
                    Accessible.name: qsTr("Keep awake until switched off")
                    onClicked: IdleService.setInhibited(true)
                }

                ActionButton {
                    text: qsTr("Resume idle")
                    enabled: IdleService.policyReady && IdleService.keepAwake
                    Accessible.name: qsTr("Resume idle stages")
                    onClicked: {
                        IdleService.setInhibited(false);
                        IdleService.clearSnooze();
                    }
                }
            }
        }

        SettingsSection {
            id: sessionSection

            Layout.fillWidth: true
            flat: true
            title: sessionAnchor.title
            iconName: "lock_clock"
            supportingText: qsTr("Master switch for the timers below; manual locking still works when off")

            SettingsSearchAnchor {
                id: sessionAnchor

                target: sessionSection
                declaration:
                    '{"id":"general.power-idle.section.session","route":"general.power-idle","title":"Lock and sleep","context":"PowerIdlePage","icon":"lock_clock","aliases":["lock","sleep","suspend","idle","timeout"]}'
            }

            SettingsRow {
                Layout.fillWidth: true
                iconName: "schedule"
                title: qsTr("Automatic idle")
                supportingText: IdleService.policyEnabled ? qsTr("Timers are active") : qsTr(
                                                                "All idle timers are paused")

                trailing: StyledSwitch {
                    checked: IdleService.policyEnabled
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Automatic idle")
                    onToggled: IdleService.setPolicyEnabled(checked)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                iconName: "lock"
                title: qsTr("Lock session")
                supportingText: root.stageSummary(IdleService.lockEnabled, IdleService.lockTimeout)

                trailing: StyledSwitch {
                    checked: IdleService.lockEnabled
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Lock session")
                    onToggled: root.configureStage("lock", checked)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                title: qsTr("Lock after")

                trailing: SearchSelectMenuField {
                    id: lockTimeout

                    Layout.preferredWidth: 180
                    options: root.timeoutOptions(IdleService.lockTimeout)
                    value: String(IdleService.lockTimeout)
                    textRole: "label"
                    valueRole: "seconds"
                    closeOnAccept: true
                    enabled: IdleService.policyReady && IdleService.lockEnabled
                    Accessible.name: qsTr("Lock after")
                    onAccepted: value => root.configureTimeout("lock", value)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                iconName: "mode_standby"
                title: qsTr("Suspend system")
                supportingText: root.stageSummary(IdleService.suspendEnabled, IdleService.suspendTimeout)

                trailing: StyledSwitch {
                    checked: IdleService.suspendEnabled
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Suspend system")
                    onToggled: root.configureStage("suspend", checked)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                title: qsTr("Sleep after")

                trailing: SearchSelectMenuField {
                    id: suspendTimeout

                    Layout.preferredWidth: 180
                    options: root.timeoutOptions(IdleService.suspendTimeout)
                    value: String(IdleService.suspendTimeout)
                    textRole: "label"
                    valueRole: "seconds"
                    closeOnAccept: true
                    enabled: IdleService.policyReady && IdleService.suspendEnabled
                    Accessible.name: qsTr("Sleep after")
                    onAccepted: value => root.configureTimeout("suspend", value)
                }
            }
        }

        SettingsSection {
            id: displaySection

            Layout.fillWidth: true
            flat: true
            title: displayAnchor.title
            iconName: "display_settings"

            SettingsSearchAnchor {
                id: displayAnchor

                target: displaySection
                declaration:
                    '{"id":"general.power-idle.section.display","route":"general.power-idle","title":"Display power","context":"PowerIdlePage","icon":"display_settings","aliases":["dim","screen off","monitor"]}'
            }

            SettingsRow {
                Layout.fillWidth: true
                iconName: "display_settings"
                title: qsTr("Turn off displays")
                supportingText: root.stageSummary(IdleService.displayOffEnabled,
                                                  IdleService.displayOffTimeout)

                trailing: StyledSwitch {
                    checked: IdleService.displayOffEnabled
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Turn off displays")
                    onToggled: root.configureStage("displayOff", checked)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                title: qsTr("Display-off timeout")

                trailing: SearchSelectMenuField {
                    id: displayTimeout

                    Layout.preferredWidth: 180
                    options: root.timeoutOptions(IdleService.displayOffTimeout)
                    value: String(IdleService.displayOffTimeout)
                    textRole: "label"
                    valueRole: "seconds"
                    closeOnAccept: true
                    enabled: IdleService.policyReady && IdleService.displayOffEnabled
                    Accessible.name: qsTr("Display-off timeout")
                    onAccepted: value => root.configureTimeout("displayOff", value)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                iconName: "brightness_4"
                title: qsTr("Dim screen")
                supportingText: root.stageSummary(IdleService.dimEnabled, IdleService.dimTimeout)

                trailing: StyledSwitch {
                    checked: IdleService.dimEnabled
                    enabled: IdleService.policyReady
                    Accessible.name: qsTr("Dim screen")
                    onToggled: root.configureStage("dim", checked)
                }
            }

            SettingsRow {
                Layout.fillWidth: true
                title: qsTr("Dim timeout")

                trailing: SearchSelectMenuField {
                    id: dimTimeout

                    Layout.preferredWidth: 180
                    options: root.timeoutOptions(IdleService.dimTimeout)
                    value: String(IdleService.dimTimeout)
                    textRole: "label"
                    valueRole: "seconds"
                    closeOnAccept: true
                    enabled: IdleService.policyReady && IdleService.dimEnabled
                    Accessible.name: qsTr("Dim timeout")
                    onAccepted: value => root.configureTimeout("dim", value)
                }
            }

            GeneralSliderSetting {
                title: qsTr("Dim percentage")
                from: 10
                to: 80
                stepSize: 1
                suffix: "%"
                enabled: IdleService.policyReady && IdleService.dimEnabled
                value: IdleService.dimFraction * 100
                onMoved: value => IdleService.setDimFraction(value / 100)
            }
        }

        SettingsRow {
            Layout.fillWidth: true
            iconName: "restart_alt"
            title: qsTr("Reload policy file")
            supportingText: qsTr("Re-read settings after an external edit")

            trailing: ActionButton {
                text: qsTr("Reload")
                onClicked: IdleService.refreshPolicy()
            }
        }
    }
}
