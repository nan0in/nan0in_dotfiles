pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

// Temporary Background-layer surface. It is created only while a Waywallen
// wallpaper change is animating, so it is stacked above Waywallen's own
// Background surface and below the Bottom-layer desktop cards. The shaders
// output the old wallpaper outside the reveal and transparent pixels inside,
// letting Waywallen's live surface show through the disc/fade.
Variants {
    model: Quickshell.screens

    delegate: Loader {
        id: transitionLoader

        required property var modelData

        active: WaywallenTransitionService.overlayWanted
        sourceComponent: PanelWindow {
            id: panel

            readonly property int generation: WaywallenTransitionService.token
            property int submittedFrames: 0

            // Do not map a black/empty frame while the old image is decoding.
            visible: oldImage.status === Image.Ready
            screen: transitionLoader.modelData
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "clavis-waywallen-transition"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            mask: Region {
                item: Item {}
            }

            Item {
                id: surface

                anchors.fill: parent
                clip: true

                readonly property string screenName: String(transitionLoader.modelData.name)
                readonly property int textureWidth: Math.min(Math.max(1, Math.round(width)), 8192)
                readonly property int textureHeight: Math.min(Math.max(1, Math.round(height)), 8192)

                Item {
                    id: oldContent

                    anchors.fill: parent

                    Rectangle {
                        anchors.fill: parent
                        color: "black"
                    }

                    Image {
                        id: oldImage

                        anchors.fill: parent
                        source: Paths.fileUrl(WaywallenTransitionService.sourceForScreen(surface.screenName))
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        onStatusChanged: {
                            if (status === Image.Error)
                                Qt.callLater(() => WaywallenTransitionService.surfaceFailed(
                                                       panel.generation));
                        }
                    }
                }

                Item {
                    id: transparentContent

                    anchors.fill: parent
                }

                // The sources are hidden by hideSource; the ShaderEffectSource
                // itself stays invisible so the transparent hole shows the
                // compositor's Waywallen surface instead of the old image.
                ShaderEffectSource {
                    id: oldTexture

                    sourceItem: oldContent
                    hideSource: true
                    live: true
                    visible: false
                    textureSize: Qt.size(surface.textureWidth, surface.textureHeight)
                }

                ShaderEffectSource {
                    id: transparentTexture

                    sourceItem: transparentContent
                    hideSource: true
                    live: true
                    visible: false
                    textureSize: Qt.size(1, 1)
                }

                ShaderEffect {
                    id: reveal

                    anchors.fill: parent
                    property variant source1: oldTexture
                    property variant source2: transparentTexture
                    property real progress: WaywallenTransitionService.progress
                    property real smoothness: 0.1
                    property real aspectRatio: surface.width / Math.max(1, surface.height)
                    property real centerX: WaywallenTransitionService.discCenterX
                    property real centerY: WaywallenTransitionService.discCenterY
                    property real fillMode: 2
                    property vector4d fillColor: Qt.vector4d(0, 0, 0, 1)
                    property real imageWidth1: surface.width
                    property real imageHeight1: surface.height
                    property real imageWidth2: surface.width
                    property real imageHeight2: surface.height
                    property real screenWidth: surface.width
                    property real screenHeight: surface.height
                    fragmentShader: Paths.fileUrl(Paths.assetsDir + (WaywallenTransitionService.usesDisc
                                                                     ? "/shaders/wallpaper/qsb/wp_disc.frag.qsb" :
                                                                       "/shaders/wallpaper/qsb/wp_fade.frag.qsb"))
                }

                Connections {
                    target: surface.Window.window

                    function onFrameSwapped() {
                        if (!WaywallenTransitionService.armed || WaywallenTransitionService.prepared
                                || oldImage.status !== Image.Ready || !panel.backingWindowVisible)
                            return;
                        panel.submittedFrames += 1;
                        if (panel.submittedFrames < 2) {
                            // Submit a second opaque frame so the image upload
                            // and ShaderEffectSource are both in the scene graph.
                            surface.Window.window.update();
                            return;
                        }
                        WaywallenTransitionService.surfacePresented(surface.screenName, panel.generation);
                    }
                }
            }
        }
    }
}
