/*
 * KWin-Lanes overlay: while a window is dragged with the cursor at an output's top
 * edge, show the lane it will fill on release (the kwin-lanes script does the fill).
 *
 * This draws its own window because the outline that KWin lends to scripts is the
 * same one KWin hides on every drag step, so showing it from a script flickers.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
import QtQuick
import org.kde.kwin as KWinComponents

Item {
    id: root

    readonly property int edgePx: 4
    property var dragging: null
    property rect target: Qt.rect(0, 0, 0, 0)
    property bool showing: false
    onShowingChanged: showing ? overlay.show() : overlay.hide()

    function laneAtCursor() {
        const c = KWinComponents.Workspace.cursorPos;
        const outs = KWinComponents.Workspace.screens;
        for (let i = 0; i < outs.length; ++i) {
            const g = outs[i].geometry;
            if (c.x < g.x || c.x >= g.x + g.width || c.y < g.y || c.y >= g.y + g.height)
                continue;
            if (c.y > g.y + edgePx)
                return null;
            const tiling = KWinComponents.Workspace.tilingForScreen(outs[i]);
            const tiles = tiling && tiling.rootTile ? tiling.rootTile.tiles : [];
            if (!tiles || tiles.length < 2)
                return KWinComponents.Workspace.clientArea(2 /* MaximizeArea */, outs[i], KWinComponents.Workspace.currentDesktop);
            for (let t = 0; t < tiles.length; ++t) {
                const tg = tiles[t].absoluteGeometry;
                if (c.x >= tg.x && c.x < tg.x + tg.width)
                    return tg;
            }
            return null;
        }
        return null;
    }

    function update() {
        const r = laneAtCursor();
        if (!r) {
            showing = false;
            return;
        }
        const nr = Qt.rect(Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height));
        if (nr.x !== target.x || nr.y !== target.y || nr.width !== target.width || nr.height !== target.height)
            target = nr;
        showing = true;
    }

    function hook(w) {
        if (!w || !w.normalWindow)
            return;
        w.interactiveMoveResizeStarted.connect(() => { if (w.move) root.dragging = w; });
        w.interactiveMoveResizeStepped.connect(() => { if (root.dragging === w) root.update(); });
        w.interactiveMoveResizeFinished.connect(() => {
            if (root.dragging === w) {
                root.dragging = null;
                root.showing = false;
            }
        });
    }

    Connections {
        target: KWinComponents.Workspace
        function onWindowAdded(w) { root.hook(w); }
    }

    Component.onCompleted: {
        const l = KWinComponents.Workspace.windows;
        for (let i = 0; i < l.length; ++i)
            hook(l[i]);
    }

    Window {
        id: overlay
        flags: Qt.FramelessWindowHint | Qt.BypassWindowManagerHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        color: "transparent"
        visible: false
        x: root.target.x
        y: root.target.y
        width: Math.max(1, root.target.width)
        height: Math.max(1, root.target.height)

        Rectangle {
            anchors.fill: parent
            anchors.margins: 8
            radius: 10
            color: Qt.rgba(0.24, 0.56, 0.9, 0.18)
            border.color: Qt.rgba(0.24, 0.56, 0.9, 0.85)
            border.width: 2
        }
    }
}
