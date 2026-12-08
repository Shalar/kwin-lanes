/*
 * KWin-Lanes — DisplayFusion-style monitor splitting for Plasma 6.
 *
 *  - Lanes are the top-level tiles of each output's KWin custom tiling layout
 *    (current virtual desktop). No split => one lane covering the whole output.
 *  - Tells every "Lane Tasks" panel widget where the lanes are, so it can split
 *    its icons at the lane boundaries.
 *  - Maximize fills the window's lane instead of the whole output.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

var APPLET = "org.kwinlanes.tasks";
var LOG = "kwin-lanes:";
var DEBUG = false;

// ---------------------------------------------------------------- config

var cfg = {};

function asBool(v, def) {
    if (v === undefined || v === null || v === "") return def;
    if (typeof v === "boolean") return v;
    return String(v).toLowerCase() === "true";
}

function loadConfig() {
    cfg.updateWidgets = asBool(readConfig("UpdateWidgets", true), true);
    cfg.maximizeToLane = asBool(readConfig("MaximizeToLane", true), true);
    cfg.excluded = String(readConfig("ExcludedClasses", ""))
        .toLowerCase().split(",")
        .map(function (s) { return s.trim(); })
        .filter(function (s) { return s.length > 0; });
}

// ---------------------------------------------------------------- lanes

function laneTiles(output) {
    var tiling = workspace.tilingForScreen(output);
    if (!tiling || !tiling.rootTile) return [];
    var root = tiling.rootTile;
    var kids = root.tiles || [];
    var out = [];
    for (var i = 0; i < kids.length; i++) out.push(kids[i]);
    return out;
}

// Lanes per plasmashell screen index: [{ vertical, lanes: [[start, length], ...] }].
// No split on an output => a single lane covering it.
function computeLanes() {
    var order = workspace.screenOrder;
    var result = [];
    for (var s = 0; s < order.length; s++) {
        var o = order[s];
        var sg = o.geometry;
        var root = workspace.tilingForScreen(o).rootTile;
        var tiles = laneTiles(o);
        if (tiles.length < 2) {
            result.push({ vertical: false, lanes: [[sg.x, sg.width]] });
            continue;
        }
        var vertical = root.layoutDirection === 2; // 1 = horizontal, 2 = vertical
        var lanes = [];
        for (var i = 0; i < tiles.length; i++) {
            var g = tiles[i].absoluteGeometry;
            lanes.push(vertical ? [Math.round(g.y), Math.round(g.height)]
                                : [Math.round(g.x), Math.round(g.width)]);
        }
        result.push({ vertical: vertical, lanes: lanes });
    }
    return result;
}

// ---------------------------------------------------------------- push lanes to widgets

var lastSignature = "";
var syncTimer = new QTimer();
syncTimer.singleShot = true;
syncTimer.interval = 300;
syncTimer.timeout.connect(syncWidgets);

function scheduleSync() {
    if (cfg.updateWidgets) syncTimer.start();
}

// Runs inside plasmashell (kept as a string: KWin's JS engine cannot stringify functions).
// It writes the lanes into every Lane Tasks widget's config. It must never read
// properties of a panel whose screen is disconnected: in Plasma 6.8 that crashes
// plasmashell, hence the screenCount guard.
var PLASMA_SYNC = [
    "function (byScreen, applet) {",
    "    var updated = 0;",
    "    var ps = panels();",
    "    for (var i = 0; i < ps.length; i++) {",
    "        var p = ps[i];",
    "        if (p.screen < 0 || p.screen >= screenCount) continue;",
    "        var info = byScreen[p.screen];",
    "        if (!info) continue;",
    "        var ws = p.widgets();",
    "        for (var j = 0; j < ws.length; j++) {",
    "            if (ws[j].type !== applet) continue;",
    "            ws[j].currentConfigGroup = [\"General\"];",
    "            ws[j].writeConfig(\"lanes\", JSON.stringify(info.lanes));",
    "            ws[j].writeConfig(\"lanesVertical\", info.vertical);",
    "            ws[j].reloadConfig();",
    "            updated++;",
    "        }",
    "    }",
    "    print(\"updated \" + updated + \" widget(s)\");",
    "}"
].join("\n");

function syncWidgets() {
    if (!cfg.updateWidgets) return;
    var byScreen = computeLanes();
    var sig = JSON.stringify(byScreen);
    if (sig === lastSignature) return;
    lastSignature = sig;
    var js = "(" + PLASMA_SYNC + ")(" + sig + "," + JSON.stringify(APPLET) + ");";
    callDBus("org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript", js,
             function (reply) { if (DEBUG) print(LOG, "lane sync:", reply); });
}

// Track layout changes on every output's current root tile.
var watchedRoots = [];
var watchedTilings = [];

function watchTiling() {
    var outs = workspace.screens;
    for (var i = 0; i < outs.length; i++) {
        var tiling = workspace.tilingForScreen(outs[i]);
        if (!tiling) continue;
        if (watchedTilings.indexOf(tiling) < 0) {
            watchedTilings.push(tiling);
            tiling.rootTileChanged.connect(function () { watchTiling(); scheduleSync(); });
        }
        var root = tiling.rootTile;
        if (root && watchedRoots.indexOf(root) < 0) {
            watchedRoots.push(root);
            root.layoutModified.connect(scheduleSync);
        }
    }
}

// ---------------------------------------------------------------- maximize -> lane

var laneState = {};   // internalId -> { restore: rect } for windows we put in a lane
var busy = false;
var bypassOnce = {};  // internalId -> true: next maximize is a real one

function isExcluded(w) {
    var cls = String(w.resourceClass || "").toLowerCase();
    return cfg.excluded.indexOf(cls) >= 0;
}

function laneTileFor(w, rect) {
    var o = w.output;
    if (!o) return null;
    var tiles = laneTiles(o);
    if (tiles.length < 2) return null;
    var cx = rect.x + rect.width / 2, cy = rect.y + rect.height / 2;
    for (var i = 0; i < tiles.length; i++) {
        var g = tiles[i].absoluteGeometry;
        if (cx >= g.x && cx < g.x + g.width && cy >= g.y && cy < g.y + g.height) return tiles[i];
    }
    // Centre outside every tile (e.g. over a panel): pick the closest on the split axis.
    var best = null, bestD = Infinity;
    for (var j = 0; j < tiles.length; j++) {
        var t = tiles[j].absoluteGeometry;
        var d = Math.abs(t.x + t.width / 2 - cx) + Math.abs(t.y + t.height / 2 - cy);
        if (d < bestD) { bestD = d; best = tiles[j]; }
    }
    return best;
}

function copyRect(r) { return { x: r.x, y: r.y, width: r.width, height: r.height }; }

// Run fn once KWin has finished the current geometry/maximize transaction.
function later(ms, fn) {
    var t = new QTimer();
    t.singleShot = true;
    t.interval = ms;
    t.timeout.connect(function () { fn(); t.destroy && t.destroy(); });
    t.start();
}

function fillTile(w, tile) {
    busy = true;
    try {
        w.tile = tile;
        if (w.tile !== tile) {
            // Tile refused: fill the lane geometry directly.
            var g = tile.absoluteGeometry, pad = tile.padding || 0;
            w.frameGeometry = { x: g.x + pad, y: g.y + pad,
                                width: g.width - 2 * pad, height: g.height - 2 * pad };
        }
    } finally {
        busy = false;
    }
}

var pending = {}; // internalId -> "lane" | "restore": action to run once the unmaximize settles

// KWin clears w.tile when a window maximizes and re-applies it after unmaximize, both
// asynchronously. So: on full maximize, decide what to do, unmaximize, and act once
// the window has settled back into its normal state.
function onMaximizeChanged(w) {
    var id = String(w.internalId);
    if (DEBUG) print(LOG, "maxChanged", w.caption, "mode", w.maximizeMode, "busy", busy,
                     "tile", !!w.tile, "state", !!laneState[id], "pending", pending[id]);
    if (busy || !cfg.maximizeToLane) return;
    if (w.maximizeMode !== 3) return; // only full maximize (horizontal + vertical)
    if (bypassOnce[id]) { delete bypassOnce[id]; return; }
    if (isExcluded(w) || laneTiles(w.output).length < 2) return; // normal maximize

    pending[id] = laneState[id] ? "restore" : "lane";
    busy = true;
    try { w.setMaximize(false, false); } finally { busy = false; }
    later(60, function () { applyPending(w); });
}

function applyPending(w) {
    var id = String(w.internalId);
    var action = pending[id];
    delete pending[id];
    if (!action || w.deleted) return;
    if (action === "restore") {
        var state = laneState[id];
        delete laneState[id];
        busy = true;
        try {
            w.tile = null;
            if (state) w.frameGeometry = state.restore;
        } finally { busy = false; }
        return;
    }
    // "lane": the window is back at its pre-maximize geometry (or its old KWin tile).
    var restore = copyRect(w.frameGeometry);
    var tile = laneTileFor(w, restore);
    if (!tile) return;
    laneState[id] = { restore: restore };
    fillTile(w, tile);
}

function hookWindow(w) {
    if (!w || !w.normalWindow) return;
    w.maximizedChanged.connect(function () { onMaximizeChanged(w); });
    w.tileChanged.connect(function () {
        if (busy || w.tile) return;
        // Maybe the user dragged it out of its lane. Check once things settle, because
        // KWin also drops the tile briefly while (un)maximizing.
        later(400, function () {
            var id = String(w.internalId);
            if (!w.deleted && !w.tile && w.maximizeMode === 0 && !pending[id]) delete laneState[id];
        });
    });
}


// ---------------------------------------------------------------- launch into lane

// When an app is launched from a lane's task manager, the widget records the lane
// ("pendingLaunch"). The next matching window that appears is moved into that lane.
var PLASMA_LAUNCH_HINT = [
    "function (applet, clear) {",
    "    var ps = panels(), found = \"\";",
    "    for (var i = 0; i < ps.length; i++) {",
    "        var p = ps[i];",
    "        if (p.screen < 0 || p.screen >= screenCount) continue;",
    "        var ws = p.widgets();",
    "        for (var j = 0; j < ws.length; j++) {",
    "            if (ws[j].type !== applet) continue;",
    "            ws[j].currentConfigGroup = [\"General\"];",
    "            var v = ws[j].readConfig(\"pendingLaunch\", \"\");",
    "            if (v && !found) found = v;",
    "            if (clear && v) ws[j].writeConfig(\"pendingLaunch\", \"\");",
    "        }",
    "    }",
    "    print(found);",
    "}"
].join("\n");

function normApp(s) {
    return String(s || "").toLowerCase().replace(/^applications:/, "").replace(/\.desktop$/, "");
}

function launchHint(clear, cb) {
    var js = "(" + PLASMA_LAUNCH_HINT + ")(" + JSON.stringify(APPLET) + "," + (clear ? "true" : "false") + ");";
    callDBus("org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript", js,
             function (reply) { if (cb) cb(String(reply || "").trim()); });
}

function hintMatches(p, w) {
    var want = normApp(p.appId);
    if (!want) return true;
    var have = [normApp(w.desktopFileName), normApp(w.resourceClass), normApp(w.resourceName)];
    for (var i = 0; i < have.length; i++) {
        if (have[i] && (have[i] === want || want.indexOf(have[i]) >= 0 || have[i].indexOf(want) >= 0)) return true;
    }
    return false;
}

function moveIntoLane(w, p, recheck) {
    var g = w.frameGeometry;
    var laneLen = p.end - p.start;
    var a0 = p.vertical ? g.y : g.x;
    var a1 = a0 + (p.vertical ? g.height : g.width);
    if (a0 >= p.start && a1 <= p.end) return; // already entirely inside the lane
    print(LOG, recheck ? "re-placing" : "placing", w.caption, "window", Math.round(a0), "-", Math.round(a1), "into lane", p.start, "-", p.end);
    if (p.vertical) {
        var h = Math.min(g.height, laneLen - 16);
        w.frameGeometry = { x: g.x, y: p.start + (laneLen - h) / 2, width: g.width, height: h };
    } else {
        var wd = Math.min(g.width, laneLen - 16);
        w.frameGeometry = { x: p.start + (laneLen - wd) / 2, y: g.y, width: wd, height: g.height };
    }
    if (DEBUG) print(LOG, "placed", w.caption, "in lane", p.start, "-", p.end);
}

// The widget's hint can reach plasmashell's config a moment after the window maps,
// so look a few times. Only a matching window uses the hint up.
function placeInLane(w, attempt) {
    if (!w || !w.normalWindow || w.transient) return;
    attempt = attempt || 0;
    launchHint(false, function (text) {
        var p = null;
        if (text) { try { p = JSON.parse(text); } catch (e) { p = null; } }
        if (p && Date.now() - p.t > 20000) p = null; // stale
        if (p && !hintMatches(p, w))
            print(LOG, "launch hint for", p.appId, "does not match", w.desktopFileName, w.resourceClass, "(try", attempt + ")");
        if (!p || !hintMatches(p, w)) {
            if (attempt < 5 && !w.deleted) later(200, function () { placeInLane(w, attempt + 1); });
            return;
        }
        launchHint(true, null);
        moveIntoLane(w, p);
        // KWin's placement or the app restoring its own geometry can move the window
        // back right after it appears, so check again for a little while.
        [100, 300, 700, 1500].forEach(function (ms) {
            later(ms, function () {
                if (!w.deleted && !w.move && !w.resize) moveIntoLane(w, p, true);
            });
        });
    });
}


// ---------------------------------------------------------------- drag to top edge -> lane

// KWin's own "maximize when dragged to the top edge" previews the whole screen, so
// install.sh turns it off and this does the same per lane: a window released with the
// cursor at an output's top edge fills the lane under the cursor. The preview while
// dragging comes from the separate kwin-lanes-dragpreview script.
var EDGE_PX = 4;
var dragState = {}; // internalId -> { restore, tile }

function laneTileAtCursor() {
    var c = workspace.cursorPos;
    var outs = workspace.screens;
    for (var i = 0; i < outs.length; i++) {
        var g = outs[i].geometry;
        if (c.x < g.x || c.x >= g.x + g.width || c.y < g.y || c.y >= g.y + g.height) continue;
        if (c.y > g.y + EDGE_PX) return null;
        var tiles = laneTiles(outs[i]);
        if (tiles.length < 2) return { output: outs[i], tile: null }; // no split: whole screen
        for (var t = 0; t < tiles.length; t++) {
            var tg = tiles[t].absoluteGeometry;
            if (c.x >= tg.x && c.x < tg.x + tg.width) return { output: outs[i], tile: tiles[t] };
        }
        return null;
    }
    return null;
}

function onDragStep(w) {
    var st = dragState[String(w.internalId)];
    if (!st || !w.move) return;
    // The preview is drawn by the kwin-lanes-dragpreview script.
    st.target = cfg.maximizeToLane ? laneTileAtCursor() : null;
}

function hookDrag(w) {
    if (!w || !w.normalWindow) return;
    w.interactiveMoveResizeStarted.connect(function () {
        if (!w.move) return;
        var id = String(w.internalId);
        // A window that already fills a lane keeps its original size to return to.
        var restore = laneState[id] ? laneState[id].restore : copyRect(w.frameGeometry);
        dragState[id] = { restore: restore, target: null };
    });
    w.interactiveMoveResizeStepped.connect(function () { onDragStep(w); });
    w.interactiveMoveResizeFinished.connect(function () {
        var id = String(w.internalId);
        var st = dragState[id];
        delete dragState[id];
        if (!st || !st.target || isExcluded(w)) return;
        if (!st.target.tile) {
            bypassOnce[id] = true;
            w.setMaximize(true, true);
            return;
        }
        var tile = st.target.tile;
        later(0, function () {
            laneState[id] = { restore: st.restore };
            fillTile(w, tile);
        });
    });
}

// ---------------------------------------------------------------- startup

loadConfig();

var existing = workspace.windowList();
for (var i = 0; i < existing.length; i++) { hookWindow(existing[i]); hookDrag(existing[i]); }
workspace.windowAdded.connect(hookWindow);
workspace.windowAdded.connect(hookDrag);
workspace.windowAdded.connect(function (w) { placeInLane(w, 0); });
workspace.windowRemoved.connect(function (w) { delete laneState[String(w.internalId)]; });

watchTiling();
workspace.screensChanged.connect(function () { watchTiling(); scheduleSync(); });
workspace.currentDesktopChanged.connect(function () { watchTiling(); scheduleSync(); });
options.configChanged.connect(function () { loadConfig(); lastSignature = ""; scheduleSync(); });

registerShortcut("KWinLanesFullMaximize", "KWin-Lanes: Maximize window to whole screen", "",
    function () {
        var w = workspace.activeWindow;
        if (!w) return;
        var id = String(w.internalId);
        if (w.maximizeMode === 3) { w.setMaximize(false, false); return; }
        if (laneState[id]) { busy = true; w.tile = null; busy = false; delete laneState[id]; }
        bypassOnce[id] = true;
        w.setMaximize(true, true);
    });

registerShortcut("KWinLanesResync", "KWin-Lanes: Re-send lanes to panel widgets", "",
    function () { lastSignature = ""; syncWidgets(); });

// plasmashell restarted: its widgets need the lanes again.
var shellWatch = new QTimer();
shellWatch.interval = 5000;
shellWatch.timeout.connect(function () {
    callDBus("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
             "GetNameOwner", "org.kde.plasmashell", function (owner) {
        if (owner && owner !== shellOwner) { shellOwner = owner; lastSignature = ""; scheduleSync(); }
    });
});
var shellOwner = "";
shellWatch.start();

scheduleSync();
print(LOG, "started; lanes:", JSON.stringify(computeLanes()));
