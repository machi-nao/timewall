#!/usr/bin/env python3
"""Aerial patch for the Plasma 6.8-style lock screen (anchor based).

usage: patch-plasma68.py INPUT.qml OUTPUT.qml HOME_DIR

Every anchor must exist exactly once, otherwise nothing is written
and the exit code is 1.
"""
import sys

if len(sys.argv) != 4:
    sys.exit("usage: patch-plasma68.py INPUT.qml OUTPUT.qml HOME_DIR")
src, dst, home = sys.argv[1:4]
s = open(src, encoding="utf-8").read()

A_IMPORT = "import QtQml\n"
A_MOUSE = "    MouseArea {\n        id: lockScreenRoot\n"
A_SRC = "Component.onCompleted: source = wallpaper\n"

for a in (A_IMPORT, A_MOUSE, A_SRC):
    n = s.count(a)
    if n != 1:
        print("anchor not found exactly once (%d): %r" % (n, a))
        sys.exit(1)

BLOCK = '''    // -- Aerial video background (TimeWall, plasma68 variant) --
    readonly property bool aerialActive: aerialPlayer.mediaStatus !== MediaPlayer.NoMedia && aerialPlayer.mediaStatus !== MediaPlayer.InvalidMedia
    property bool aerialFrozen: false
    property bool aerialArmed: false

    Timer { interval: 1500; running: true; onTriggered: lockScreenUi.aerialArmed = true }

    MediaPlayer {
        id: aerialPlayer
        source: "file://@HOME@/.cache/aerial/current.mp4"
        videoOutput: aerialVideo
        loops: MediaPlayer.Infinite
        property bool seeked: false
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia && !seeked && duration > 0) {
                seeked = true
                position = Math.floor(Math.random() * duration * 0.95)
            }
        }
        Component.onCompleted: play()
    }

    Item {
        id: aerialStage
        anchors.fill: parent
        VideoOutput {
            id: aerialVideo
            anchors.fill: parent
            visible: lockScreenUi.aerialActive
            fillMode: VideoOutput.PreserveAspectCrop
        }
        Image {
            id: aerialStill
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            cache: false
            visible: lockScreenUi.aerialFrozen && status === Image.Ready
        }
    }

    function aerialDoFreeze() {
        if (aerialFrozen) return
        aerialFrozen = true
        aerialPlayer.pause()
        aerialVideo.grabToImage(function(r) {
            var ok = r.saveToFile("@HOME@/.cache/lockframe.png")
            console.log("aerial: frame saved =", ok)
            if (ok) aerialStill.source = "file://@HOME@/.cache/lockframe.png"
        })
    }

    // Freeze the video the moment the lock screen UI is woken up
    // (mouse move, key press or click), using the stock wake-up logic.
    Connections {
        target: lockScreenRoot
        function onUiVisibleChanged() {
            if (lockScreenRoot.uiVisible && lockScreenUi.aerialArmed && lockScreenUi.aerialActive) {
                console.log("aerial: freeze (ui visible)")
                lockScreenUi.aerialDoFreeze()
            }
        }
    }

'''.replace("@HOME@", home)

s = s.replace(A_IMPORT, "import QtMultimedia\n" + A_IMPORT, 1)
s = s.replace(A_MOUSE, BLOCK + A_MOUSE, 1)
s = s.replace(
    A_SRC,
    "Component.onCompleted: source = Qt.binding(function() { return lockScreenUi.aerialActive ? aerialStage : wallpaper })\n",
    1)
open(dst, "w", encoding="utf-8").write(s)
print("ok")
