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
    var appName = entry && entry.name ? String(entry.name) : appId
    cached = { icon: Quickshell.iconPath(iconName, true) || "", name: appName }
    appMetadataCache[appId] = cached
    return cached
  }

  function dominantColorForIcon(icon) {
    if (!icon) return "#9aa0a6"
    return iconDominantColorCache[String(icon)] || "#9aa0a6"
  }

  function hasDominantColorForIcon(icon) {
    return !!icon && iconDominantColorCache[String(icon)] !== undefined
  }

  function cacheDominantColor(icon, color) {
    if (!icon || !color) return
    iconDominantColorCache[String(icon)] = color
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
      var metadata = root.metadataForApp(appId)
      var at = window.lastIpcObject && window.lastIpcObject.at ? window.lastIpcObject.at : [0, 0]
      var app = {
        key: String(window.address || ""),
        appId: appId,
        name: metadata.name,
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
        var app = current.apps[a]
        app.workspaceGroupStart = a === 0
        app.workspaceGroupWidth = groupWidth
        app.workspaceGroupColor = groupColor
        delete app.hasPosition
        delete app.screenX
        delete app.screenY
        result.push(app)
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
    Quickshell.execDetached(["sh", "-c",
      "omarchy-shell zm.recent-app-menu openApps >/dev/null 2>&1 || omarchy-shell omarchy.dock apps >/dev/null 2>&1 || omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'"])
  }

  function focusNextEmptyWorkspace(screen) {
    var monitor = Hyprland.monitorFor(screen)
    if (!monitor || !monitor.name) return

    var maxId = 0
    var workspaces = Hyprland.workspaces.values || []
    for (var i = 0; i < workspaces.length; i++) {
      var id = Number(workspaces[i] && workspaces[i].id)
      if (Number.isFinite(id) && id > 0) maxId = Math.max(maxId, id)
    }

    var monitorName = String(monitor.name).replace(/\\/g, "\\\\").replace(/\"/g, "\\\"")
    Hyprland.dispatch('hl.dsp.focus({ monitor = "' + monitorName + '" })')
    Hyprland.dispatch('hl.dsp.focus({ workspace = "' + String(maxId + 1) + '" })')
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

  function moveAppToNextWorkspace(windowAddress) {
    var windows = Hyprland.toplevels.values
    var targetAddress = String(windowAddress || "")
    if (targetAddress.indexOf("0x") !== 0) targetAddress = "0x" + targetAddress
    for (var i = 0; i < windows.length; i++) {
      var toplevel = windows[i]
      var address = String(toplevel.address || "")
      if (address.indexOf("0x") !== 0) address = "0x" + address
      if (address !== targetAddress) continue
      var workspace = toplevel.workspace
      if (!workspace || Number(workspace.id) < 1) return
      // Use an explicit destination based on the window's workspace so this
      // also works when the indicator is showing an app from another workspace.
      var nextWorkspaceId = Number(workspace.id) + 1
      var dispatch = "hl.dsp.window.move({ workspace = " + String(nextWorkspaceId)
        + ", window = 'address:" + address + "' })"
      Quickshell.execDetached(["hyprctl", "dispatch", dispatch])
      return
    }
  }

  AppSwitcher { service: root }

  IpcHandler {
    target: "omarchy-col-switcher"
    function setBarGrayActive(value: string): void { root.barGrayActive = value === "true" }
  }
}
