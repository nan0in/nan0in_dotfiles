import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Clavis.Niri
import qs.Common
import qs.Services

PanelWindow {
    id: root

    required property var targetScreen
    screen: targetScreen
    visible: RegionSelectionService.active
    color: root.frozenUsable ? "black" : "transparent"

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "clavis-region-selector"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible && !root.finishing && root.keyboardScreen
                                 ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property real pointerX: width / 2
    property real pointerY: height / 2
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragCurrentX: 0
    property real dragCurrentY: 0
    property bool dragging: false
    property bool awaitingAction: false
    property bool includePointer: false
    property string dragOperation: ""
    property rect dragBounds: Qt.rect(0, 0, 0, 0)
    property point dragOrigin: Qt.point(0, 0)
    readonly property int resizeHitMargin: 12
    readonly property string pointerOperation: root.dragging ? root.dragOperation : root.operationAt(root.pointerX,
                                                                                                     root.pointerY)

    readonly property string frozenSource: {
        const name = String(root.targetScreen.name || "");
        const path = String(RegionSelectionService.captureFrames[name] || "");
        return path !== "" ? Paths.fileUrl(path) : "";
    }
    readonly property bool frozenUsable: root.frozenSource !== "" && frozenFrame.status !== Image.Error
    readonly property bool finishing: RegionSelectionService.finishing
    readonly property string finishingLabel: {
        if (RegionSelectionService.finishingMode === "copy")
            return qsTr("Copying…");
        if (RegionSelectionService.finishingMode === "edit")
            return qsTr("Opening editor…");
        return qsTr("Saving…");
    }
    readonly property bool waitForAction: RegionSelectionService.currentAction === "screenshot"
    readonly property bool keyboardScreen: RegionSelectionService.activeScreen === null
                                           ? root.targetScreen.name === Niri.currentOutput :
                                             RegionSelectionService.activeScreen === root.targetScreen

    readonly property real selectionX: Math.min(dragStartX, dragCurrentX)
    readonly property real selectionY: Math.min(dragStartY, dragCurrentY)
    readonly property real selectionWidth: Math.abs(dragCurrentX - dragStartX)
    readonly property real selectionHeight: Math.abs(dragCurrentY - dragStartY)
    readonly property bool hasSelection: selectionWidth > 0 && selectionHeight > 0
    readonly property color guideColor: Appearance.colors.colPrimary
    readonly property color guideMuted: Appearance.applyAlpha(guideColor, 0.72)
    readonly property color selectionFill: Appearance.applyAlpha(guideColor, 0.12)

    function resetSelection() {
        root.dragging = false;
        root.dragOperation = "";
        root.awaitingAction = false;
        root.includePointer = false;
        root.dragStartX = 0;
        root.dragStartY = 0;
        root.dragCurrentX = 0;
        root.dragCurrentY = 0;
    }

    function operationAt(x, y) {
        if (!root.awaitingAction || !root.hasSelection)
            return "select";
        const left = root.selectionX, right = left + root.selectionWidth;
        const top = root.selectionY, bottom = top + root.selectionHeight;
        const margin = root.resizeHitMargin;
        if (x < left - margin || x > right + margin || y < top - margin || y > bottom + margin)
            return "select";
        const horizontal = Math.min(Math.abs(x - left), Math.abs(x - right)) <= margin ? (Math.abs(x - left)
                                                                                          <= Math.abs(x
                                                                                                      - right)
                                                                                          ? "w" : "e") : "";
        const vertical = Math.min(Math.abs(y - top), Math.abs(y - bottom)) <= margin ? (Math.abs(y - top)
                                                                                        <= Math.abs(y
                                                                                                    - bottom)
                                                                                        ? "n" : "s") : "";
        return vertical + horizontal || "move";
    }

    function startDrag(x, y) {
        const operation = root.operationAt(x, y);
        if (operation === "select")
            root.resetSelection();
        root.dragBounds = Qt.rect(root.selectionX, root.selectionY, root.selectionWidth,
                                  root.selectionHeight);

        root.dragOrigin = Qt.point(x, y);
        root.dragOperation = operation;
        if (operation === "select") {
            root.dragStartX = Math.max(0, Math.min(x, root.width));
            root.dragStartY = Math.max(0, Math.min(y, root.height));
            root.dragCurrentX = root.dragStartX;
            root.dragCurrentY = root.dragStartY;
        }
        root.dragging = true;
    }

    function updateDrag(x, y) {
        if (root.dragOperation === "select") {
            root.dragCurrentX = Math.max(0, Math.min(x, root.width));
            root.dragCurrentY = Math.max(0, Math.min(y, root.height));
            return;
        }
        let left = root.dragBounds.x, top = root.dragBounds.y;
        let right = left + root.dragBounds.width, bottom = top + root.dragBounds.height;
        if (root.dragOperation === "move") {
            left = Math.max(0, Math.min(left + x - root.dragOrigin.x, root.width - root.dragBounds.width));
            top = Math.max(0, Math.min(top + y - root.dragOrigin.y, root.height - root.dragBounds.height));
            right = left + root.dragBounds.width;
            bottom = top + root.dragBounds.height;
        } else {
            const minimum = RegionSelectionService.minimumSelectionSize;
            if (root.dragOperation.indexOf("w") !== -1)
                left = Math.max(0, Math.min(x, right - minimum));
            if (root.dragOperation.indexOf("e") !== -1)
                right = Math.max(left + minimum, Math.min(x, root.width));
            if (root.dragOperation.indexOf("n") !== -1)
                top = Math.max(0, Math.min(y, bottom - minimum));
            if (root.dragOperation.indexOf("s") !== -1)
                bottom = Math.max(top + minimum, Math.min(y, root.height));
        }
        root.dragStartX = left;
        root.dragStartY = top;
        root.dragCurrentX = right;
        root.dragCurrentY = bottom;
    }

    function cancelDrag() {
        if (!root.dragging)
            return;
        if (root.dragOperation === "select") {
            root.resetSelection();
            return;
        }
        root.dragStartX = root.dragBounds.x;
        root.dragStartY = root.dragBounds.y;
        root.dragCurrentX = root.dragBounds.x + root.dragBounds.width;
        root.dragCurrentY = root.dragBounds.y + root.dragBounds.height;
        root.dragging = false;
        root.dragOperation = "";
    }

    function finishSelection(mode, pointer) {
        if (!RegionSelectionService.accept(root.targetScreen, root.selectionX, root.selectionY,
                                           root.selectionWidth, root.selectionHeight, mode || "edit", pointer
                                           === true)) {
            root.resetSelection();
        }
    }

    function beginSelectionAction() {
        if (!root.hasSelection || root.selectionWidth < RegionSelectionService.minimumSelectionSize
                || root.selectionHeight < RegionSelectionService.minimumSelectionSize) {
            root.resetSelection();
            return;
        }
        if (root.waitForAction) {
            RegionSelectionService.activeScreen = root.targetScreen;
            root.awaitingAction = true;
            return;
        }
        root.finishSelection("edit", root.includePointer);
    }

    onVisibleChanged: {
        if (visible) {
            resetSelection();
            keyboardGateway.forceActiveFocus();
        }
    }

    mask: Region {
        item: interactionArea
    }

    Image {
        id: frozenFrame
        anchors.fill: parent
        source: root.frozenSource
        fillMode: Image.Stretch
        asynchronous: true
        cache: true
        smooth: true
        opacity: status === Image.Ready ? 1 : 0
        visible: root.frozenSource !== "" && status !== Image.Error

        onStatusChanged: {
            if (status === Image.Error)
                console.warn("Region selector: cannot load frozen frame " + root.frozenSource);
        }
    }

    Item {
        id: keyboardGateway
        anchors.fill: parent
        focus: root.visible

        Keys.onPressed: event => {
            if (root.finishing) {
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape) {
                event.accepted = true;
                RegionSelectionService.cancel();
                return;
            }
            if (!root.awaitingAction || root.dragging)
                return;

            const noCtrl = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                root.finishSelection("save", root.includePointer);
            } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
                event.accepted = true;
                root.finishSelection("copy", root.includePointer);
            } else if (event.key === Qt.Key_E && noCtrl) {
                event.accepted = true;
                root.finishSelection("edit", root.includePointer);
            } else if (event.key === Qt.Key_P && noCtrl) {
                event.accepted = true;
                root.includePointer = !root.includePointer;
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colScrim
        visible: !root.hasSelection
    }

    Item {
        anchors.fill: parent
        visible: root.hasSelection

        Rectangle {
            x: 0
            y: 0
            width: parent.width
            height: root.selectionY
            color: Appearance.colors.colScrim
        }

        Rectangle {
            x: 0
            y: root.selectionY + root.selectionHeight
            width: parent.width
            height: Math.max(0, parent.height - y)
            color: Appearance.colors.colScrim
        }

        Rectangle {
            x: 0
            y: root.selectionY
            width: root.selectionX
            height: root.selectionHeight
            color: Appearance.colors.colScrim
        }

        Rectangle {
            x: root.selectionX + root.selectionWidth
            y: root.selectionY
            width: Math.max(0, parent.width - x)
            height: root.selectionHeight
            color: Appearance.colors.colScrim
        }
    }

    Rectangle {
        x: Math.round(root.pointerX)
        y: 0
        width: 1
        height: parent.height
        color: root.guideMuted
        visible: !root.awaitingAction
    }

    Rectangle {
        x: 0
        y: Math.round(root.pointerY)
        width: parent.width
        height: 1
        color: root.guideMuted
        visible: !root.awaitingAction
    }

    Rectangle {
        id: selectionFrame
        x: Math.round(root.selectionX)
        y: Math.round(root.selectionY)
        width: Math.round(root.selectionWidth)
        height: Math.round(root.selectionHeight)
        radius: Appearance.rounding.extraSmall
        visible: root.hasSelection
        color: root.selectionFill
        border.width: 2
        border.color: root.guideColor
    }

    Item {
        anchors.fill: parent
        visible: root.awaitingAction && !root.finishing

        Repeater {
            model: [
                {
                    edge: "nw",
                    x: 0,
                    y: 0
                },
                {
                    edge: "n",
                    x: 0.5,
                    y: 0
                },
                {
                    edge: "ne",
                    x: 1,
                    y: 0
                },
                {
                    edge: "e",
                    x: 1,
                    y: 0.5
                },
                {
                    edge: "se",
                    x: 1,
                    y: 1
                },
                {
                    edge: "s",
                    x: 0.5,
                    y: 1
                },
                {
                    edge: "sw",
                    x: 0,
                    y: 1
                },
                {
                    edge: "w",
                    x: 0,
                    y: 0.5
                }
            ]

            delegate: Rectangle {
                required property var modelData
                x: Math.round(root.selectionX + root.selectionWidth * modelData.x - width / 2)
                y: Math.round(root.selectionY + root.selectionHeight * modelData.y - height / 2)
                width: 10
                height: 10
                radius: 2
                color: "#ffffff"
                border.width: 2
                border.color: "#000000"

                Rectangle {
                    anchors.centerIn: parent
                    width: 4
                    height: 4
                    color: root.guideColor
                    visible: interactionArea.containsMouse && root.pointerOperation === modelData.edge
                }
            }
        }
    }

    Rectangle {
        id: dimensionLabel
        readonly property real preferredX: root.selectionX + root.selectionWidth - width
        readonly property real preferredY: root.selectionY > height + 20 ? root.selectionY - height - 8 :
                                                                           root.selectionY
                                                                           + root.selectionHeight + 8

        x: Math.max(12, Math.min(preferredX, root.width - width - 12))
        y: Math.max(12, Math.min(preferredY, root.height - height - 12))
        width: dimensionRow.implicitWidth + 24
        height: 36
        radius: Appearance.rounding.full
        visible: root.hasSelection && !root.finishing
        color: Appearance.colors.colSurfaceContainerHighest

        RowLayout {
            id: dimensionRow
            anchors.centerIn: parent
            spacing: 7

            Text {
                text: "crop_free"
                font.family: Fonts.materialSymbolsRounded
                font.pixelSize: 17
                color: Appearance.colors.colPrimary
            }

            Text {
                text: Math.round(root.selectionWidth) + " × " + Math.round(root.selectionHeight)
                font.family: Fonts.numeric
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnSurface
            }
        }
    }

    Rectangle {
        id: instructionLabel
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            topMargin: 24
        }
        width: instructionRow.implicitWidth + 28
        height: 40
        radius: Appearance.rounding.full
        visible: !root.awaitingAction
        color: Appearance.colors.colPrimaryContainer

        RowLayout {
            id: instructionRow
            anchors.centerIn: parent
            spacing: 8

            Text {
                text: "drag_pan"
                font.family: Fonts.materialSymbolsRounded
                font.pixelSize: 18
                color: Appearance.colors.colOnPrimaryContainer
            }

            Text {
                text: qsTr("Drag to select a region  ·  Esc to cancel")
                font.family: Fonts.ui
                font.pixelSize: 13
                color: Appearance.colors.colOnPrimaryContainer
            }
        }
    }

    Rectangle {
        id: actionBar
        anchors {
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
            bottomMargin: 28
        }
        width: actionRow.implicitWidth + 28
        height: 40
        radius: Appearance.rounding.full
        visible: root.awaitingAction && !root.finishing
        color: Appearance.colors.colSurfaceContainerHighest

        RowLayout {
            id: actionRow
            anchors.centerIn: parent
            spacing: 8

            Text {
                text: "keyboard"
                font.family: Fonts.materialSymbolsRounded
                font.pixelSize: 18
                color: Appearance.colors.colPrimary
            }

            Text {
                text: qsTr("Space save  ·  Ctrl+C copy  ·  E edit  ·  P pointer %1  ·  Esc cancel").arg(
                          root.includePointer ? "✓" : "")
                font.family: Fonts.ui
                font.pixelSize: 12
                color: Appearance.colors.colOnSurface
            }
        }
    }

    Rectangle {
        id: finishingBar
        anchors {
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
            bottomMargin: 28
        }
        width: finishingRow.implicitWidth + 28
        height: 40
        radius: Appearance.rounding.full
        visible: root.finishing
        color: Appearance.colors.colSurfaceContainerHighest

        RowLayout {
            id: finishingRow
            anchors.centerIn: parent
            spacing: 8

            Text {
                text: "hourglass_top"
                font.family: Fonts.materialSymbolsRounded
                font.pixelSize: 18
                color: Appearance.colors.colPrimary
            }

            Text {
                text: root.finishingLabel
                font.family: Fonts.ui
                font.pixelSize: 12
                color: Appearance.colors.colOnSurface
            }
        }
    }

    Item {
        id: pointerCrosshair
        z: 100
        visible: root.visible && interactionArea.containsMouse && !root.finishing && !(root.awaitingAction
                                                                                       && root.includePointer)
        x: Math.round(root.pointerX)
        y: Math.round(root.pointerY)

        readonly property int armLength: 12
        readonly property int centerGap: 3
        readonly property int outlineWidth: 3

        Rectangle {
            x: -pointerCrosshair.outlineWidth / 2
            y: -pointerCrosshair.centerGap - pointerCrosshair.armLength
            width: pointerCrosshair.outlineWidth
            height: pointerCrosshair.armLength
            color: "#000000"
        }

        Rectangle {
            x: -0.5
            y: -pointerCrosshair.centerGap - pointerCrosshair.armLength
            width: 1
            height: pointerCrosshair.armLength
            color: "#ffffff"
        }

        Rectangle {
            x: -pointerCrosshair.outlineWidth / 2
            y: pointerCrosshair.centerGap
            width: pointerCrosshair.outlineWidth
            height: pointerCrosshair.armLength
            color: "#000000"
        }

        Rectangle {
            x: -0.5
            y: pointerCrosshair.centerGap
            width: 1
            height: pointerCrosshair.armLength
            color: "#ffffff"
        }

        Rectangle {
            x: -pointerCrosshair.centerGap - pointerCrosshair.armLength
            y: -pointerCrosshair.outlineWidth / 2
            width: pointerCrosshair.armLength
            height: pointerCrosshair.outlineWidth
            color: "#000000"
        }

        Rectangle {
            x: -pointerCrosshair.centerGap - pointerCrosshair.armLength
            y: -0.5
            width: pointerCrosshair.armLength
            height: 1
            color: "#ffffff"
        }

        Rectangle {
            x: pointerCrosshair.centerGap
            y: -pointerCrosshair.outlineWidth / 2
            width: pointerCrosshair.armLength
            height: pointerCrosshair.outlineWidth
            color: "#000000"
        }

        Rectangle {
            x: pointerCrosshair.centerGap
            y: -0.5
            width: pointerCrosshair.armLength
            height: 1
            color: "#ffffff"
        }

        Rectangle {
            x: -2.5
            y: -2.5
            width: 5
            height: 5
            color: "#000000"
        }

        Rectangle {
            x: -1.5
            y: -1.5
            width: 3
            height: 3
            color: "#ffffff"
        }
    }

    MouseArea {
        id: interactionArea
        anchors.fill: parent
        enabled: !root.finishing
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        cursorShape: root.finishing || (root.awaitingAction && root.includePointer) ? Qt.ArrowCursor :
                                                                                      Qt.BlankCursor

        onEntered: {
            root.pointerX = mouseX;
            root.pointerY = mouseY;
        }

        onPositionChanged: mouse => {
            root.pointerX = mouse.x;
            root.pointerY = mouse.y;
            if (root.dragging) {
                root.updateDrag(mouse.x, mouse.y);
            }
        }

        onPressed: mouse => {
            keyboardGateway.forceActiveFocus();
            RegionSelectionService.activeScreen = root.targetScreen;
            root.pointerX = mouse.x;
            root.pointerY = mouse.y;
            root.startDrag(mouse.x, mouse.y);
        }

        onReleased: mouse => {
            if (!root.dragging)
                return;

            root.updateDrag(mouse.x, mouse.y);
            root.dragging = false;
            root.dragOperation = "";
            root.beginSelectionAction();
        }

        onCanceled: root.cancelDrag()
    }
}
