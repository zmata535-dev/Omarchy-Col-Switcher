import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "."

Item {
  id: root
  property var shell: null
  property bool barGrayActive: false
  // Desktop-entry and icon resolution can touch the filesystem. These values are
  // stable for the lifetime of the shell, so keep them out of the hot refresh
  // path (which runs for every affected screen).
  property var appMetadataCache: ({})
  property var iconDominantColorCache: ({})
  readonly property string focusedWindowAddress: {
    var active = ToplevelManager.activeToplevel
    if (!active) return ""
    var windows = Hyprland.toplevels.values
    for (var i = 0; i < windows.length; i++)
      if (windows[i].wayland === active) return String(windows[i].address || "")
    return ""
  }

  readonly property var workspaceGroupColors: [
    "#F2A6A6", "#F3C18A", "#E9D77B", "#A9D4A5",
    "#91D7D9", "#A9B9F0", "#C4A7E8", "#E6A9D2"
  ]

  function workspaceGroupColor(workspaceId, groupIndex) {
    var baseIndex = Math.abs(Number(workspaceId) * 17 + 3) % workspaceGroupColors.length
    var contrastingStep = 3
    var index = (baseIndex + Number(groupIndex) * contrastingStep) % workspaceGroupColors.length
    return workspaceGroupColors[index]
  }

  function metadataForApp(appId) {
    var cached = appMetadataCache[appId]
    if (cached) return cached

    var entry = DesktopEntries.heuristicLookup(appId)
    var iconName = entry && entry.icon ? entry.icon : appId
    cached = { icon: Quickshell.iconPath(iconName, true) }
    appMetadataCache[appId] = cached
    return cached
  }

  function dominantColorForIcon(icon) {
    return iconDominantColorCache[icon] || "#9aa0a6"
  }

  function hasDominantColorForIcon(icon) {
    return iconDominantColorCache[icon] !== undefined
  }

  function cacheDominantColor(icon, color) {
    iconDominantColorCache[icon] = color
  }

  function runningAppsForScreen(screen) {
    var monitor = Hyprland.monitorFor(screen)
    var windows = Hyprland.toplevels.values
    var groupsByWorkspace = ({})
    var groups = []
    for (var i = 0; i < windows.length; i++) {
      var window = windows[i]
      var wayland = window.wayland
      if (!wayland || wayland.parent || !wayland.appId) continue
      var workspace = window.workspace
      var windowMonitor = workspace && workspace.monitor ? workspace.monitor : window.monitor
      if (monitor && windowMonitor && windowMonitor.name !== monitor.name) continue

      var workspaceId = workspace ? Number(workspace.id) : -1
      var workspaceKey = String(workspaceId)
      var group = groupsByWorkspace[workspaceKey]
      if (!group) {
        group = {
          id: workspaceId,
          name: workspace ? String(workspace.name || workspace.id) : "Other",
          apps: []
        }
        groupsByWorkspace[workspaceKey] = group
        groups.push(group)
      }

      var appId = String(wayland.appId)
      var ipc = window.lastIpcObject
      var floatingValue = ipc ? ipc.floating : window.floating
      var isFloating = floatingValue === true || floatingValue === 1
        || floatingValue === "1" || floatingValue === "true"
      var metadata = root.metadataForApp(appId)
      var at = window.lastIpcObject && window.lastIpcObject.at ? window.lastIpcObject.at : [0, 0]
      var app = {
        key: String(window.address || ""),
        appId: appId,
        workspaceId: workspaceId,
        floating: isFloating,
        icon: metadata.icon,
        title: String(wayland.title || appId),
        screenX: Number(at[0]),
        screenY: Number(at[1]),
        hasPosition: !!(window.lastIpcObject && window.lastIpcObject.at
          && window.lastIpcObject.at.length >= 2)
      }
      group.apps.push(app)
    }

    groups.sort(function(a, b) {
      var aNumeric = /^-?\d+$/.test(a.name)
      var bNumeric = /^-?\d+$/.test(b.name)
      if (aNumeric !== bNumeric) return aNumeric ? 1 : -1
      if (!aNumeric && a.name !== b.name) return a.name < b.name ? -1 : 1
      return a.id - b.id
    })
    var result = []
    for (var g = 0; g < groups.length; g++) {
      var current = groups[g]
      current.apps.sort(function(a, b) {
        if (a.hasPosition !== b.hasPosition) return a.hasPosition ? -1 : 1
        if (a.hasPosition && a.screenX !== b.screenX) return a.screenX - b.screenX
        if (a.hasPosition && a.screenY !== b.screenY) return a.screenY - b.screenY
        return a.key < b.key ? -1 : (a.key > b.key ? 1 : 0)
      })
      if (g > 0) result.push({ workspaceGap: true })
      var groupColor = root.workspaceGroupColor(current.id, g)
      var groupWidth = current.apps.length * 30 + Math.max(0, current.apps.length - 1) * 6
      for (var a = 0; a < current.apps.length; a++) {
        current.apps[a].workspaceGroupStart = a === 0
        current.apps[a].workspaceGroupWidth = groupWidth
        current.apps[a].workspaceGroupColor = groupColor
        result.push(current.apps[a])
      }
    }
    return result
  }

  function focusApp(windowAddress) {
    var windows = Hyprland.toplevels.values
    for (var i = 0; i < windows.length; i++) {
      var toplevel = windows[i]
      var wayland = toplevel.wayland
      if (wayland && !wayland.parent && String(toplevel.address || "") === String(windowAddress)) {
        var workspace = toplevel.workspace
        if (workspace && !workspace.active) workspace.activate()
        wayland.activate()
        return
      }
    }
  }

  function launchApp(appId) {
    var entry = DesktopEntries.heuristicLookup(String(appId || ""))
    if (!entry || entry.noDisplay || !entry.id || !entry.command || entry.command.length === 0) return
    var appLibrary = root.shell && root.shell.appLibrary ? root.shell.appLibrary : null
    if (appLibrary && typeof appLibrary.launch === "function")
      appLibrary.launch(entry.id, String(entry.name || entry.id))
    else if (typeof entry.execute === "function")
      entry.execute()
  }

  function openApps() {
    if (barGrayActive) return
    Quickshell.execDetached(["omarchy-shell", "omarchy-qmenu", "openApps"])
  }

  function closeAppWindow(windowAddress) {
    var windows = Hyprland.toplevels.values
    for (var i = 0; i < windows.length; i++) {
      var toplevel = windows[i]
      var wayland = toplevel.wayland
      if (wayland && !wayland.parent && String(toplevel.address || "") === String(windowAddress)) {
        wayland.close()
        return
      }
    }
  }

  AppSwitcher { service: root }

  IpcHandler {
    target: "omarchy-col-switcher"
    function setBarGrayActive(value: string): void { root.barGrayActive = value === "true" }
  }
}
