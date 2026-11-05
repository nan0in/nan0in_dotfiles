import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

PanelWindow {
    id: root

    required property var targetScreen

    readonly property bool shown: ColorPickerService.ready && targetScreen !== null
                                  && ColorPickerService.targetScreenName === String(targetScreen.name)
    readonly property color surfaceColor: BlurService.solidBackgroundColor(
                                              Appearance.m3colors.m3surfaceContainerHigh)
    readonly property color onSurfaceColor: Appearance.m3colors.m3onSurface
    readonly property color outlineColor: Appearance.m3colors.m3outlineVariant
    readonly property int loupeSize: 164
    readonly property int loupeZoom: 12
    readonly property real loupeX: {
        let value = ColorPickerService.pointerX + 30;
        if (value + root.loupeWidth > root.width - 16)
            value = ColorPickerService.pointerX - root.loupeWidth - 30;
        return Math.max(16, Math.min(value, root.width - root.loupeWidth - 16));
    }
    readonly property real loupeY: {
        let value = ColorPickerService.pointerY + 30;
        if (value + root.loupeHeight > root.height - 16)
            value = ColorPickerService.pointerY - root.loupeHeight - 30;
        return Math.max(16, Math.min(value, root.height - root.loupeHeight - 16));
    }
    readonly property real loupeWidth: root.loupeSize + 24
    readonly property real loupeHeight: root.loupeSize + 92

    screen: targetScreen
    visible: root.shown
    color: "black"
    exclusiveZone: 0
    WlrLayershell.namespace: "clavis-color-picker"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    onVisibleChanged: {
        if (root.visible)
            keyCatcher.forceActiveFocus();
    }

    Item {
        id: keyCatcher

        anchors.fill: parent
        focus: root.visible
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                ColorPickerService.close();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (ColorPickerService.picked)
                    ColorPickerService.close();
                else
                    ColorPickerService.pick();
                event.accepted = true;
            }
        }
    }

    Image {
        id: frozenScreen

        anchors.fill: parent
        // Bind directly so decoding starts as soon as grim writes the file.
        source: ColorPickerService.screenshotUrl
        fillMode: Image.Stretch
        asynchronous: true
        cache: false
        smooth: true
        mipmap: false
        opacity: status === Image.Ready ? 1 : 0

        onStatusChanged: {
            if (status === Image.Error)
                ColorPickerService.fail("");
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: ColorPickerService.picked ? Qt.ArrowCursor : Qt.CrossCursor

        onPositionChanged: mouse => {
            if (!ColorPickerService.picked)
                ColorPickerService.setPointer(mouse.x, mouse.y);
        }
        onEntered: {
            if (!ColorPickerService.picked)
                ColorPickerService.setPointer(mouseX, mouseY);
        }
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                ColorPickerService.close();
                return;
            }
            if (ColorPickerService.picked)
                ColorPickerService.close();
            else if (frozenScreen.status === Image.Ready)
                ColorPickerService.pick();
        }
    }

    // Thin guides keep the target readable on busy wallpapers.
    Rectangle {
        x: Math.round(ColorPickerService.pointerX)
        y: 0
        width: 1
        height: parent.height
        visible: ColorPickerService.pointerValid && !ColorPickerService.picked
        color: Appearance.applyAlpha(Appearance.m3colors.m3onSurface, 0.42)
    }

    Rectangle {
        x: 0
        y: Math.round(ColorPickerService.pointerY)
        width: parent.width
        height: 1
        visible: ColorPickerService.pointerValid && !ColorPickerService.picked
        color: Appearance.applyAlpha(Appearance.m3colors.m3onSurface, 0.42)
    }

    Rectangle {
        id: instruction

        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            topMargin: 22
        }
        width: instructionRow.implicitWidth + 30
        height: 42
        radius: Appearance.rounding.full
        color: BlurService.solidBackgroundColor(Appearance.m3colors.m3primaryContainer)
        visible: frozenScreen.status === Image.Ready && !ColorPickerService.picked

        RowLayout {
            id: instructionRow

            anchors.centerIn: parent
            spacing: 9

            Text {
                text: "colorize"
                font.family: Fonts.materialSymbolsRounded
                font.pixelSize: 19
                color: Appearance.m3colors.m3onPrimaryContainer
            }

            Text {
                text: qsTr("Move to sample  ·  click to copy  ·  Esc to cancel")
                font.family: Fonts.ui
                font.pixelSize: 13
                color: Appearance.m3colors.m3onPrimaryContainer
            }
        }
    }

    Rectangle {
        id: loupe

        x: root.loupeX
        y: root.loupeY
        width: root.loupeWidth
        height: root.loupeHeight
        radius: Appearance.rounding.large
        color: root.surfaceColor
        border.width: 1
        border.color: root.outlineColor
        visible: frozenScreen.status === Image.Ready && ColorPickerService.pointerValid &&
                 !ColorPickerService.picked

        Item {
            id: magnifier

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 12
            width: root.loupeSize
            height: root.loupeSize
            clip: true

            Image {
                width: root.width * root.loupeZoom
                height: root.height * root.loupeZoom
                source: frozenScreen.source
                fillMode: Image.Stretch
                smooth: false
                mipmap: false
                x: -(ColorPickerService.pointerX * root.loupeZoom - magnifier.width / 2)
                y: -(ColorPickerService.pointerY * root.loupeZoom - magnifier.height / 2)
            }

            readonly property real sourcePixelSize: Math.max(6, root.width * root.loupeZoom / Math.max(1,
                                                                                                       ColorPickerService.imageWidth))

            Rectangle {
                anchors.centerIn: parent
                width: magnifier.sourcePixelSize
                height: magnifier.sourcePixelSize
                color: "transparent"
                border.width: 2
                border.color: "#000000"
            }

            Rectangle {
                anchors.centerIn: parent
                width: magnifier.sourcePixelSize - 2
                height: magnifier.sourcePixelSize - 2
                color: "transparent"
                border.width: 1
                border.color: "#ffffff"
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 0
                width: 1
                height: 10
                color: "#ffffff"
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: 1
                height: 10
                color: "#ffffff"
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: 0
                width: 10
                height: 1
                color: "#ffffff"
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                width: 10
                height: 1
                color: "#ffffff"
            }
        }

        Text {
            anchors {
                top: magnifier.bottom
                topMargin: 10
                horizontalCenter: parent.horizontalCenter
            }
            text: ColorPickerService.samplerReady ? ColorPickerService.currentColor.hex : qsTr("Sampling…")
            font.family: Fonts.numeric
            font.pixelSize: 21
            font.weight: Font.DemiBold
            color: root.onSurfaceColor
        }

        Text {
            anchors {
                top: magnifier.bottom
                topMargin: 36
                horizontalCenter: parent.horizontalCenter
            }
            text: ColorPickerService.samplerReady ? ColorPickerService.currentColor.rgb : " "
            font.family: Fonts.numeric
            font.pixelSize: 12
            color: Appearance.m3colors.m3onSurfaceVariant
        }

        Text {
            anchors {
                bottom: parent.bottom
                bottomMargin: 8
                horizontalCenter: parent.horizontalCenter
            }
            text: qsTr("Click to copy HEX  ·  Esc to cancel")
            font.family: Fonts.ui
            font.pixelSize: 10
            color: Appearance.m3colors.m3onSurfaceVariant
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.applyAlpha(Appearance.m3colors.m3scrim, 0.55)
        visible: ColorPickerService.picked
    }

    Rectangle {
        id: resultCard

        anchors.centerIn: parent
        width: 372
        height: resultColumn.implicitHeight + 48
        radius: Appearance.rounding.extraLarge
        color: root.surfaceColor
        border.width: 1
        border.color: root.outlineColor
        visible: ColorPickerService.picked

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: resultColumn

            anchors {
                top: parent.top
                topMargin: 24
                horizontalCenter: parent.horizontalCenter
            }
            width: parent.width - 48
            spacing: 14

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Color picked")
                font.family: Fonts.ui
                font.pixelSize: 18
                font.weight: Font.DemiBold
                color: root.onSurfaceColor
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 148
                height: 148
                radius: Appearance.rounding.large
                color: ColorPickerService.pickedColor.hex || "#000000"
                border.width: 1
                border.color: Appearance.applyAlpha(root.outlineColor, 0.8)
            }

            Rectangle {
                id: hexRow

                width: parent.width
                height: 46
                radius: Appearance.rounding.small
                color: hexMouse.containsMouse ? Appearance.colors.colLayer2Hover : "transparent"

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: "HEX"
                    font.family: Fonts.ui
                    font.pixelSize: 11
                    color: Appearance.m3colors.m3onSurfaceVariant
                }

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 58
                        verticalCenter: parent.verticalCenter
                    }
                    text: ColorPickerService.pickedColor.hex || ""
                    font.family: Fonts.numeric
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: root.onSurfaceColor
                }

                Text {
                    anchors {
                        right: parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: "content_copy"
                    font.family: Fonts.materialSymbolsRounded
                    font.pixelSize: 18
                    color: Appearance.m3colors.m3primary
                }

                MouseArea {
                    id: hexMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ColorPickerService.copyText(ColorPickerService.pickedColor.hex, "HEX")
                }
            }

            Rectangle {
                id: rgbRow

                width: parent.width
                height: 46
                radius: Appearance.rounding.small
                color: rgbMouse.containsMouse ? Appearance.colors.colLayer2Hover : "transparent"

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: "RGB"
                    font.family: Fonts.ui
                    font.pixelSize: 11
                    color: Appearance.m3colors.m3onSurfaceVariant
                }

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 58
                        verticalCenter: parent.verticalCenter
                    }
                    text: ColorPickerService.pickedColor.rgb || ""
                    font.family: Fonts.numeric
                    font.pixelSize: 14
                    color: root.onSurfaceColor
                }

                Text {
                    anchors {
                        right: parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: "content_copy"
                    font.family: Fonts.materialSymbolsRounded
                    font.pixelSize: 18
                    color: Appearance.m3colors.m3primary
                }

                MouseArea {
                    id: rgbMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ColorPickerService.copyText(ColorPickerService.pickedColor.rgb, "RGB")
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: ColorPickerService.statusMessage !== "" ? ColorPickerService.statusMessage : qsTr(
                                                                    "Click a value to copy it again")
                font.family: Fonts.ui
                font.pixelSize: 12
                color: Appearance.m3colors.m3primary
                wrapMode: Text.Wrap
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Esc to close")
                font.family: Fonts.ui
                font.pixelSize: 11
                color: Appearance.m3colors.m3onSurfaceVariant
            }
        }
    }
}
