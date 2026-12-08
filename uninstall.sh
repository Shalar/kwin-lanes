#!/bin/sh
# Disable KWin-Lanes, remove its Lane Tasks widgets from your panels (the panels stay),
# and uninstall both packages. Re-add a normal task manager afterwards if you want one.
cd "$(dirname "$0")"

qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript kwin-lanes >/dev/null 2>&1
qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript kwin-lanes-dragpreview >/dev/null 2>&1
kwriteconfig6 --file kwinrc --group Plugins --key kwin-lanes-dragpreviewEnabled false
kwriteconfig6 --file kwinrc --group Plugins --key kwin-lanesEnabled false
kwriteconfig6 --file kwinrc --group Windows --key ElectricBorderMaximize --delete   # back to KWin's default
qdbus6 org.kde.KWin /KWin reconfigure

# Panels on disconnected screens are skipped: touching them crashes plasmashell 6.8.
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
var ps = panels(), n = 0;
for (var i = 0; i < ps.length; i++) {
    var p = ps[i];
    if (p.screen < 0 || p.screen >= screenCount) continue;
    var ws = p.widgets();
    for (var j = 0; j < ws.length; j++)
        if (ws[j].type === "org.kwinlanes.tasks") { ws[j].remove(); n++; }
}
print("removed " + n + " Lane Tasks widget(s)");'
echo

kpackagetool6 -t KWin/Script -r kwin-lanes
kpackagetool6 -t KWin/Script -r kwin-lanes-dragpreview
kpackagetool6 -t Plasma/Applet -r org.kwinlanes.tasks
