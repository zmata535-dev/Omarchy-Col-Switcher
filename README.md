# Omarchy-Col-Switcher

A standalone Omarchy shell service that shows a bottom indicator for open
applications across workspaces. Click an app to focus its window, right-click
for Focus, Move to next workspace, and Close window actions, and double-click
to launch another instance when its desktop entry supports launching.

## Install

Copy this directory to `~/.config/omarchy/plugins/omarchy-col-switcher` and add
`{ "id": "omarchy-col-switcher" }` to the `plugins` array in
`~/.config/omarchy/shell.json`.

The plugin runs inside the Omarchy shell on Hyprland. Column Control can forward
Dim-It's bar-gray state so the indicator follows the shell bar's disabled
appearance.

## App-menu button, dependencies, and fallbacks

The launcher button uses this order:

1. `omarchy-shell zm.recent-app-menu openApps` opens the standalone
   **[RecentAppMenu](https://github.com/zmata535-dev/omarchy-recentapps/tree/main/RecentAppMenu)**
   service. Install and enable the `zm.recent-app-menu` plugin from the
   [omarchy-recentapps repository](https://github.com/zmata535-dev/omarchy-recentapps)
   to use its recent-first app grid.
2. If that IPC call fails, `omarchy-shell omarchy.dock apps` toggles Omarchy's
   built-in Dock app grid. Enable the `omarchy.dock` plugin for this fallback.
3. If that call also fails, `omarchy-shell shell toggle omarchy.menu
   '{"menu":"root"}'` opens the Omarchy root menu.

The first two calls suppress their error output; the shell command advances to
the next fallback when an IPC call returns failure. The `omarchy.dock apps`
method is a toggle, so it closes the Dock app grid if it is already open. The
button does nothing while Column Control has set the switcher to bar-gray mode.
The app-menu button does not call `omarchy-qmenu`.

The Dock fallback uses Omarchy's built-in [`Dock.qml`](https://github.com/omacom/omarchy/blob/quattro/shell/plugins/dock/Dock.qml)
service and [`AppGrid.qml`](https://github.com/omacom/omarchy/blob/quattro/shell/plugins/dock/AppGrid.qml)
component.

## RecentAppMenu controls

When the standalone RecentAppMenu opens, its app list starts with recently
launched apps. Its controls work as follows:

- **Workspace buttons:** numbered buttons switch to that workspace on the
  focused monitor. `‹` and `›` move to the previous or next existing workspace.
  With three or fewer workspaces, all workspace numbers and `+` are shown. With
  more than three, the active workspace is shown between navigation buttons;
  `+` appears at the end when there is no next workspace. `+` creates and
  switches to the next unused numeric workspace ID.
- **Recent / Show All:** toggles between launch history and all installed apps
  when the search field is empty. Typing a query searches the full app list in
  either mode. Recent-launch history is stored at
  `~/.config/omarchy/qmenu-recent-apps.json`.
- **Run:** executes the text in the search field as a shell command and closes
  the menu. The button is enabled only when the field contains non-whitespace
  text.

The standalone RecentAppMenu service also exposes `open`, `openApps`, `toggle`,
and `close` on the `zm.recent-app-menu` IPC target.
