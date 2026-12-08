/*
 * QML stand-in for the stock task manager's C++ Backend (which is compiled into
 * Plasma's own applet plugin and can't be loaded by another applet).
 * Jump lists, places and recent documents are not available without it.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
import QtQuick

QtObject {
    enum MiddleClickAction {
        None = 0,
        Close,
        NewInstance,
        ToggleMinimized,
        ToggleGrouping,
        BringToCurrentDesktop
    }

    property int screen: -1
    property bool hasActiveTask: false
    property bool showsOnlyCurrentScreen: false

    signal addLauncher(url url)
    signal showAllPlaces()
    signal activateTaskAtIndexRequested(int index)
    signal activatePreviousTaskRequested()
    signal activateNextTaskRequested()
    signal moveActiveTaskBackwardRequested()
    signal moveActiveTaskForwardRequested()

    function jumpListActions(launcherUrl, parent) { return []; }
    function placesActions(launcherUrl, showAllPlaces, parent) { return []; }
    function recentDocumentActions(launcherUrl, parent) { return []; }
    function setActionGroup(action) {}

    function globalRect(item) {
        if (!item)
            return Qt.rect(0, 0, 0, 0);
        const p = item.mapToGlobal(0, 0);
        return Qt.rect(Math.round(p.x), Math.round(p.y), Math.round(item.width), Math.round(item.height));
    }

    function isApplication(url) {
        const s = String(url);
        return s.startsWith("applications:") || s.endsWith(".desktop");
    }

    function parentPid(pid) { return -1; }

    function tryDecodeApplicationsUrl(launcherUrl) { return launcherUrl; }

    function applicationCategories(launcherUrl) { return []; }
}
