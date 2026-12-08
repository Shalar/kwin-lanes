# KWin-Lanes

DisplayFusion-style monitor splitting for KDE Plasma 6 (tested on Plasma/KWin 6.8.3, Wayland).

Split a monitor into **lanes** using KWin's own tiling editor, and get:

- **Lane Tasks**, a copy of Plasma 6.8.3's own icons-only task manager that **splits itself at the lane boundaries**. Each lane is a full task manager: windows of the same app stack, hovering shows window previews, and media controls, the context menu and drag-to-reorder all work as usual. A window's icon sits in the lane that holds the window's centre;
- **pins per lane**: an app you pin stays in that lane. If it's only running in another lane, its pin stays put and starts a new window in this lane;
- **launch into lane**: windows started from a lane's icons open in that lane (can be turned off under *Lanes* in the widget's settings);
- **maximize fills the lane** instead of the whole monitor. Click maximize again to get the original size back.

Everything else on the panel (start menu, pager, system tray, clock) stays as it is.

## Install

```sh
./install.sh      # installs both packages for your user and enables the KWin script
./uninstall.sh    # disables it, removes Lane Tasks widgets (panels stay), uninstalls
```

## Use

1. Add **Lane Tasks** to a panel in place of the stock task manager (right-click the panel, then *Add or Manage Widgets*), and let it fill the space between your other widgets. Pin apps by dragging them onto a lane or with *Pin to Task Manager* in an icon's context menu.
2. Press **Meta+T** and build a layout. The **top-level** tiles are the lanes, e.g. 25% / 50% / 25% columns. Tiles nested inside a lane still work for snapping, but they don't split the panel.

A monitor with no split shows a single unsplit task list.

### Settings

*System Settings → Window Management → KWin Scripts → KWin-Lanes → configure:*

| Setting | Default | |
|---|---|---|
| Send the tiling lanes to Lane Tasks panel widgets | on | |
| Maximize fills the window's lane | on | |
| Normal maximize for window classes | – | comma-separated, e.g. `mpv,steam` |

Shortcuts (unbound by default, set them in *System Settings → Shortcuts → KWin*):

- **KWin-Lanes: Maximize window to whole screen**: a real full-monitor maximize.
- **KWin-Lanes: Re-send lanes to panel widgets**

Lane Tasks widget settings: the stock *Appearance* and *Behavior* pages (they apply to every lane), plus *Lanes*: from KWin-Lanes / manual proportions (e.g. `25,50,25`) / no splitting.

## How it works

- `kwin-script/` (KWin script `kwin-lanes`) reads `workspace.tilingForScreen(output).rootTile` for the current virtual desktop. It writes the lane list (`lanes`, global coordinates) into the config of every Lane Tasks widget through `org.kde.PlasmaShell.evaluateScript`. It does this again whenever the layout or desktop changes, and when plasmashell restarts. On full maximize it unmaximizes the window and puts it into its lane's tile.
- `kwin-preview/` (QML KWin script `kwin-lanes-dragpreview`) draws the lane preview while a window is dragged to the top edge. It uses its own overlay window because the outline KWin lends to scripts is hidden again by KWin on every drag step, which made it flicker. KWin's own top-edge maximize (`ElectricBorderMaximize`) is turned off by install.sh and restored by uninstall.sh.
- `plasmoid/` (applet `org.kwinlanes.tasks`) is the stock task manager QML from plasma-desktop 6.8.3 (`applets/taskmanager/qml`, GPL-2.0-or-later). The stock `main.qml` became `LaneSection.qml`, and the new `main.qml` creates one section per lane. Each section has its own `TasksModel` and launcher list, and hides rows whose window centre is in another lane (`laneStates`). Group previews and the group popup use a DelegateModel group to list only that lane's windows. `Backend.qml` is a QML stand-in for the stock applet's C++ backend.
  - Plasma's `TasksModel.filterByRegion` was tested and not used. *Intersect* drops pinned launchers and duplicates every window that crosses a lane border; *Inside* hides those windows entirely.
  - When the widget launches an app, it writes `pendingLaunch`; the KWin script reads it when the next window appears and moves that window into the lane.

## Known limitations

- The stock C++ backend can't be loaded by another applet, so these are missing: **jump lists, recent documents and places** in the context menu, **unread/progress badges**, and the task manager's global shortcuts (Meta+1…9).
- The QML was forked from Plasma **6.8.3**. A future Plasma release may change the modules it uses; if the widget breaks after an upgrade, re-sync the fork from the matching plasma-desktop release.
- KWin stores tiling layouts **per virtual desktop**, so the lanes move when you switch between desktops with different layouts. Pins remember the screen position where they were pinned, so they always come back to the same lane.
- The titlebar maximize button doesn't show a "maximized" state for a window that fills its lane.
- Lanes split into rows (vertical layout) only line up on a vertical panel.
- Plasma 6.8 bug: reading properties of a panel that belongs to a **disconnected** screen through the scripting API crashes plasmashell. KWin-Lanes skips such panels, so keep that guard if you modify its scripts.

## License and credits

KWin-Lanes is licensed under the **GNU General Public License v2.0 or later** (GPL-2.0-or-later); see [LICENSE](LICENSE).

The Lane Tasks widget (`plasmoid/contents/ui/`) is a modified copy of the task manager from KDE's [plasma-desktop](https://invent.kde.org/plasma/plasma-desktop) 6.8.3 (`applets/taskmanager/qml`). The original copyright headers are kept in each file. The larger changes are marked with `KWin-Lanes` comments; the rest of the edits replace imports of the stock applet's compiled module with local files.
