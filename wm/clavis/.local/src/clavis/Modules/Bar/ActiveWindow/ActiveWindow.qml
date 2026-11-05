pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Clavis.Niri
import qs.Services
import qs.Common
import qs.Widgets.common

// The bar retains its layout slot, but the title has its own Wayland surface.
// The compositor selects local/capture-only surfaces in the SAME frame as
// the excluded window, without a polling race.
Item {
    id: root

    readonly property bool captureIsolatedSurface: true
    property bool animateResize: true
    // Drive the visible surface itself with the original TopBarPill animation.
    // The bar slot follows that size; an invisible proxy must not own the clock.
    readonly property var activeTitleItem: {
        const owner = ScreencastTitleService.supported ? 0 : (root.focusedWindow.id || 0);
        for (const panel of localTitleVariants.instances) {
            if (panel.modelData === owner)
                return panel.titleItem;
        }
        return null;
    }

    property bool geometryReady: false
    property real surfaceScale: 1
    property bool vertical: false
    property real maximumTitleWidth: 250
    readonly property var hostWindow: root.QsWindow.window
    readonly property var focusedWindow: Niri.focusedWindow
    property rect surfaceGeometry: Qt.rect(0, 0, 1, 1)
    property rect contentGeometry: Qt.rect(0, 0, 1, 1)

    implicitWidth: activeTitleItem ? activeTitleItem.width : measurement.implicitWidth
    implicitHeight: activeTitleItem ? activeTitleItem.height : measurement.implicitHeight

    function syncGeometry() {
        const host = root.hostWindow;
        if (!host || !host.screen || root.width <= 0 || root.height <= 0) {
            root.geometryReady = false;
            return;
        }
        const point = root.mapToItem(host.contentItem, 0, 0);
        const end = root.mapToItem(host.contentItem, root.width, root.height);
        // PanelWindow has no global x/y on Wayland. Derive the host origin
        // from its declared screen-edge anchors instead, in screen-local units.
        const anchor = host.anchors;
        const margin = host.margins;
        const left = Number(margin.left) || 0;
        const right = Number(margin.right) || 0;
        const top = Number(margin.top) || 0;
        const bottom = Number(margin.bottom) || 0;
        const originX = anchor.left ? left : (anchor.right ? host.screen.width - host.width - right : (host.screen.width - host.width) / 2);
        const originY = anchor.top ? top : (anchor.bottom ? host.screen.height - host.height - bottom : (host.screen.height - host.height) / 2);
        // Keep the Wayland surface the size of the parent bar. Resizing it on
        // every animation frame races configure/commit and blanks its buffer.
        const x = Math.round(originX);
        const y = Math.round(originY);
        const width = Math.max(1, host.width);
        const height = Math.max(1, host.height);
        root.geometryReady = [x, y, width, height].every(Number.isFinite);
        if (!root.geometryReady)
            return;
        root.surfaceScale = (end.x - point.x) / root.width;
        root.surfaceGeometry = Qt.rect(x, y, width, height);
        root.contentGeometry = Qt.rect(point.x, point.y, end.x - point.x, end.y - point.y);
    }

    ActiveWindowContent {
        id: measurement

        // Natural target size only; the visible title interpolates it once.
        animateResize: false

        // Measurement only: no title or icon is ever painted in the bar surface.
        opacity: 0
        enabled: false
        activeWindow: root.focusedWindow
        vertical: root.vertical
        maximumTitleWidth: root.maximumTitleWidth
    }

    FrameAnimation {
        running: !!root.hostWindow && root.hostWindow.visible
        onTriggered: root.syncGeometry()
    }

    // v2 filters the local title by virtual capture focus, so ID 0 can be one
    // permanently mapped surface. Text changes and resize animation happen in
    // the same scene graph, without replacing a window on each focus change.
    // Keep the per-owner path only for older compositors that require the ID.
    Variants {
        id: localTitleVariants
        model: ScreencastTitleService.supported ? [0] : ScreencastTitleService.windowIds
        delegate: Component {
            PanelWindow {
                id: titlePanel
                property alias titleItem: titleContent

                required property var modelData
                screen: root.hostWindow ? root.hostWindow.screen : null
                visible: (ScreencastTitleService.supported || modelData === (root.focusedWindow.id || 0)) && root.geometryReady && !!root.hostWindow && root.hostWindow.visible && root.visible && !WidgetState.sessionLocked
                color: "transparent"
                implicitWidth: root.surfaceGeometry.width
                implicitHeight: root.surfaceGeometry.height
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: root.hostWindow ? root.hostWindow.WlrLayershell.layer : WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                WlrLayershell.namespace: "clavis-active-window-title-" + modelData
                anchors.top: true
                anchors.left: true
                margins {
                    left: root.surfaceGeometry.x
                    top: root.surfaceGeometry.y
                }

                ActiveWindowContent {
                    id: titleContent

                    // Interpolate actual geometry inside the visible scene graph.
                    // Its natural target comes from an independent measurement,
                    // avoiding a layout -> implicit size -> layout feedback loop.
                    animateResize: false
                    x: root.contentGeometry.x
                    y: root.contentGeometry.y
                    scale: root.surfaceScale
                    transformOrigin: Item.TopLeft
                    width: measurement.implicitWidth
                    height: measurement.implicitHeight

                    Behavior on width {
                        enabled: root.animateResize && titleContent.resizeAnimationReady
                        NumberAnimation {
                            duration: Appearance.animation.standard.duration
                            easing.type: Appearance.animation.standard.type
                            easing.bezierCurve: Appearance.animation.standard.bezierCurve
                        }
                    }
                    Behavior on height {
                        enabled: root.animateResize && titleContent.resizeAnimationReady
                        NumberAnimation {
                            duration: Appearance.animation.standard.duration
                            easing.type: Appearance.animation.standard.type
                            easing.bezierCurve: Appearance.animation.standard.bezierCurve
                        }
                    }
                    activeWindow: (ScreencastTitleService.supported || titlePanel.modelData === (root.focusedWindow.id || 0)) ? root.focusedWindow : (ScreencastTitleService.windowSnapshots[titlePanel.modelData] || ({}))
                    vertical: root.vertical
                    maximumTitleWidth: root.maximumTitleWidth
                }

                CompositorBlurRegion {
                    targetWindow: titlePanel
                    backgroundItem: titleContent
                    radius: titleContent.radius
                }

                mask: Region {
                    item: titleContent
                }
            }
        }
    }
    // Extra surfaces are input-transparent and capture-only. The compositor
    // chooses ONE by actual scene stacking; no shell polling decides privacy.
    Loader {
        active: ScreencastTitleService.supported
        sourceComponent: Variants {
            model: ScreencastTitleService.windowIds

            delegate: Component {
                PanelWindow {
                    id: capturePanel

                    required property var modelData
                    readonly property var ownerWindow: {
                        return ScreencastTitleService.windowSnapshots[modelData] || ({});
                    }
                    screen: root.hostWindow ? root.hostWindow.screen : null
                    visible: root.geometryReady && !!root.hostWindow && root.hostWindow.visible && root.visible && !WidgetState.sessionLocked
                    color: "transparent"
                    implicitWidth: root.surfaceGeometry.width
                    implicitHeight: root.surfaceGeometry.height
                    exclusionMode: ExclusionMode.Ignore
                    WlrLayershell.layer: root.hostWindow ? root.hostWindow.WlrLayershell.layer : WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    WlrLayershell.namespace: "clavis-capture-window-title-" + modelData
                    anchors.top: true
                    anchors.left: true
                    margins {
                        left: root.surfaceGeometry.x
                        top: root.surfaceGeometry.y
                    }
                    mask: Region {
                        item: null
                    }

                    ActiveWindowContent {
                        id: captureContent

                        enabled: false
                        animateResize: false
                        x: root.contentGeometry.x
                        y: root.contentGeometry.y
                        scale: root.surfaceScale
                        transformOrigin: Item.TopLeft
                        width: root.width
                        height: root.height
                        activeWindow: capturePanel.ownerWindow
                        vertical: root.vertical
                        maximumTitleWidth: root.maximumTitleWidth
                    }

                    CompositorBlurRegion {
                        targetWindow: capturePanel
                        backgroundItem: captureContent
                        radius: captureContent.radius
                    }
                }
            }
        }
    }
}
