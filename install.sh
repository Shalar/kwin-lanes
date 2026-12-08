#!/bin/sh
# Install (or upgrade) KWin-Lanes for the current user and enable it.
set -e
cd "$(dirname "$0")"

kpackagetool6 -t Plasma/Applet -i plasmoid 2>/dev/null || kpackagetool6 -t Plasma/Applet -u plasmoid
kpackagetool6 -t KWin/Script -i kwin-script 2>/dev/null || kpackagetool6 -t KWin/Script -u kwin-script
kpackagetool6 -t KWin/Script -i kwin-preview 2>/dev/null || kpackagetool6 -t KWin/Script -u kwin-preview

# Restart the script so a new version is picked up (toggling the plugin alone
# does not reliably unload a running instance).
qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript kwin-lanes >/dev/null 2>&1 || true
qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript kwin-lanes-dragpreview >/dev/null 2>&1 || true
sleep 1
kwriteconfig6 --file kwinrc --group Plugins --key kwin-lanesEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key kwin-lanes-dragpreviewEnabled true
qdbus6 org.kde.KWin /KWin reconfigure

# KWin-Lanes handles "drag to the top edge" itself (per lane, with a lane preview).
kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderMaximize false
qdbus6 org.kde.KWin /KWin reconfigure

echo "KWin-Lanes installed and enabled."
echo "If an updated Lane Tasks widget looks stale: systemctl --user restart plasma-plasmashell"
