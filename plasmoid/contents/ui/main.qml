/*
 * Lane Tasks — part of KWin-Lanes.
 *
 * Hosts one LaneSection (a lane-filtered copy of the stock Plasma task manager)
 * per lane. Each section sits over the part of this widget that lines up with
 * its lane on screen, so a window's icon appears under the lane the window is in.
 * Pinned launchers are stored per lane by position, so they stay where they were
 * pinned even when the layout changes.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property rect screenGeo: Plasmoid.containment.screenGeometry
    readonly property bool haveScreen: screenGeo.width > 0 && screenGeo.height > 0
    readonly property var cfg: Plasmoid.configuration
    readonly property real screenBase: vertical ? screenGeo.y : screenGeo.x
    readonly property real screenSize: vertical ? screenGeo.height : screenGeo.width

    // ------------------------------------------------------------------ lanes

    // Lanes along the panel's axis, global coordinates: [{ start, end }]
    readonly property var lanes: {
        const whole = [{ start: screenBase, end: screenBase + screenSize }];
        if (!haveScreen)
            return [{ start: -1e9, end: 1e9 }];
        if (cfg.regionMode === "manual") {
            const parts = String(cfg.manualSplits).split(",").map(Number).filter(n => n > 0);
            const total = parts.reduce((a, b) => a + b, 0);
            if (parts.length < 1 || total <= 0)
                return whole;
            let pos = screenBase;
            return parts.map(p => {
                const l = { start: pos, end: pos + screenSize * p / total };
                pos = l.end;
                return l;
            });
        }
        if (cfg.regionMode === "auto") {
            let parsed = [];
            try { parsed = JSON.parse(cfg.lanes || "[]"); } catch (e) { parsed = []; }
            // Lanes split along the other axis can't be laid out on this panel.
            if (parsed.length > 0 && Boolean(cfg.lanesVertical) === vertical)
                return parsed.map(l => ({ start: l[0], end: l[0] + l[1] }));
        }
        return whole;
    }

    // Fraction of the screen (0..1) -> lane index.
    function laneAtFraction(f: real): int {
        const c = screenBase + f * screenSize;
        for (let i = 0; i < lanes.length; ++i) {
            if (c >= lanes[i].start && c < lanes[i].end)
                return i;
        }
        return f < 0.5 ? 0 : lanes.length - 1;
    }

    function laneCentreFraction(i: int): real {
        if (!haveScreen || screenSize <= 0)
            return 0;
        return ((lanes[i].start + lanes[i].end) / 2 - screenBase) / screenSize;
    }

    // ------------------------------------------------------------------ pins per lane

    // [{ url, pos }] where pos is the screen fraction it was pinned at.
    readonly property var pinned: {
        try { return JSON.parse(cfg.laneLaunchers || "[]"); } catch (e) { return []; }
    }

    function launchersForLane(i: int): var {
        return pinned.filter(p => laneAtFraction(p.pos) === i).map(p => p.url);
    }

    function saveLaneLaunchers(i: int, urls: var): void {
        const list = Array.from(urls).map(u => String(u));
        const mine = pinned.filter(p => laneAtFraction(p.pos) === i);
        if (JSON.stringify(mine.map(p => p.url)) === JSON.stringify(list))
            return;
        const others = pinned.filter(p => laneAtFraction(p.pos) !== i);
        // Keep the original position of pins that were already here, so switching
        // between layouts doesn't make them drift.
        const updated = list.map(url => {
            const old = mine.find(p => p.url === url);
            return { url, pos: old ? old.pos : laneCentreFraction(i) };
        });
        cfg.laneLaunchers = JSON.stringify(others.concat(updated));
    }

    // ------------------------------------------------------------------ launches

    property int lastLaunchLane: -1
    property double lastLaunchTime: 0

    // Lane that shows "starting…" tasks: the lane something was launched from.
    function startupLane(): int {
        return (Date.now() - lastLaunchTime < 20000 && lastLaunchLane >= 0) ? lastLaunchLane : 0;
    }

    // Remember where a launch came from; the KWin-Lanes script reads this and
    // places the new window in that lane.
    function noteLaunch(lane: int, appId: string): void {
        lastLaunchLane = lane;
        lastLaunchTime = Date.now();
        if (!cfg.launchIntoLane)
            return;
        const l = lanes[lane];
        cfg.pendingLaunch = JSON.stringify({
            appId: String(appId || ""), start: l.start, end: l.end,
            vertical: vertical, t: lastLaunchTime
        });
        // Write it out now: Plasma otherwise saves applet config with a delay, and
        // the new window usually appears before that.
        if (typeof cfg.writeConfig === "function")
            cfg.writeConfig();
    }

    // ------------------------------------------------------------------ layout

    preferredRepresentation: fullRepresentation
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    Layout.fillWidth: !vertical
    Layout.fillHeight: vertical
    Layout.minimumWidth: vertical ? 0 : Kirigami.Units.gridUnit
    Layout.minimumHeight: vertical ? Kirigami.Units.gridUnit : 0

    readonly property bool anyAttention: {
        for (let i = 0; i < sections.count; ++i) {
            const s = sections.itemAt(i);
            if (s && s.tasksModel.anyTaskDemandsAttention)
                return true;
        }
        return false;
    }
    Binding {
        target: Plasmoid
        property: "status"
        value: root.anyAttention && root.cfg.unhideOnAttention
               ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.PassiveStatus
        restoreMode: Binding.RestoreBinding
    }

    // Where this widget starts on screen along the panel axis. Neighbouring
    // widgets can move it without notifying us, so re-check periodically.
    property real origin: 0
    function updateOrigin(): void {
        const p = root.mapToGlobal(0, 0);
        const o = vertical ? p.y : p.x;
        if (o !== origin)
            origin = o;
    }
    Component.onCompleted: updateOrigin()
    onWidthChanged: updateOrigin()
    onHeightChanged: updateOrigin()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.updateOrigin() }

    readonly property real extent: vertical ? height : width

    Repeater {
        id: sections
        model: root.lanes

        LaneSection {
            id: section
            required property var modelData
            required property int index

            laneIndex: index
            laneHost: root
            laneStart: modelData.start
            laneEnd: modelData.end
            laneVertical: root.vertical
            laneLaunchers: root.launchersForLane(laneIndex)

            readonly property real a: Math.max(0, Math.min(root.extent, modelData.start - root.origin))
            readonly property real b: Math.max(0, Math.min(root.extent, modelData.end - root.origin))
            readonly property real gap: laneIndex > 0 ? Kirigami.Units.smallSpacing : 0

            x: root.vertical ? 0 : a + gap
            y: root.vertical ? a + gap : 0
            width: root.vertical ? root.width : Math.max(0, b - a - gap)
            height: root.vertical ? Math.max(0, b - a - gap) : root.height
            visible: b - a > 1
            clip: true
        }
    }

    // Dividers at lane boundaries.
    Repeater {
        model: root.lanes.length > 1 ? root.lanes.slice(1) : []
        Rectangle {
            required property var modelData
            readonly property real at: modelData.start - root.origin
            visible: at > 0 && at < root.extent
            color: Kirigami.Theme.textColor
            opacity: 0.25
            x: root.vertical ? root.width * 0.2 : at
            y: root.vertical ? at : root.height * 0.2
            width: root.vertical ? root.width * 0.6 : 1
            height: root.vertical ? 1 : root.height * 0.6
        }
    }
}
