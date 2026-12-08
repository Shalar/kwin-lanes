/*
 * KWin-Lanes drag preview: entry point. KWin keeps compiled QML for its whole
 * lifetime, keyed by file URL, so load the real overlay with a fresh URL each time
 * the script starts; updates then take effect without restarting KWin.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
import QtQuick

Loader {
    source: Qt.resolvedUrl("Overlay.qml") + "?v=" + Date.now()
}
