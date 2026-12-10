import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: root
  required property var service

  Variants {
    model: Quickshell.screens

    Scope {
      id: screenScope
      required property var modelData

      property var appEntries: []
      property string appEntriesSignature: ""
      property var windowTitles: ({})
      property string windowTitlesSignature: ""
      property bool indicatorRevealed: false
      property bool edgeHovered: false
      property bool indicatorHovered: false
      property bool popupMenuOpen: false
      property bool appMarkExpanded: false

      function activeWorkspaceIsEmpty() {
        var monitor = Hyprland.monitorFor(modelData)
        var workspace = monitor ? monitor.activeWorkspace : null
        var windows = workspace && workspace.toplevels ? workspace.toplevels.values : []
        return windows.length === 0
      }

      function eventTargetsScreen(event, name) {
        var monitor = Hyprland.monitorFor(modelData)
        if (!monitor) return false
        if (name === "focusedmon" || name === "focusedmonv2") {
          var eventMonitor = String(event.data || "").split(",")[0].trim()
          if (eventMonitor) return eventMonitor === monitor.name
        }
        var focusedMonitor = Hyprland.focusedMonitor
        return !!focusedMonitor && focusedMonitor.name === monitor.name
      }

      function updateIndicatorReveal() {
        if (edgeHovered || indicatorHovered || popupMenuOpen) {
          indicatorHide.stop()
          indicatorRevealed = true
        } else {
          indicatorHide.restart()
        }
      }

      function indicatorWidth() {
        var width = 30 // The always-present app-grid launcher.
        for (var i = 0; i < appEntries.length; i++)
          width += appEntries[i].workspaceGap ? Style.space(10) : 30
        return width + appEntries.length * 6 + 36
          + (appEntries.length > 0 ? 6 + Style.space(4) : 0)
      }

      function refreshAppEntries() {
        if (root.service.barGrayActive) {
          if (appEntries.length > 0) appEntries = []
          appEntriesSignature = ""
          if (windowTitlesSignature !== "") {
            windowTitles = ({})
            windowTitlesSignature = ""
          }
          return
        }
        var entries = root.service.runningAppsForScreen(modelData)
        var titles = ({})
        var titleEntries = []
        var signatureEntries = []
        for (var i = 0; i < entries.length; i++) {
          var entry = entries[i]
          if (!entry.workspaceGap) {
            var key = String(entry.key)
            var title = String(entry.title || entry.name || key)
            titles[key] = title
            titleEntries.push([key, title])
            signatureEntries.push([
              key, entry.appId, entry.name, entry.icon,
              entry.workspaceGroupStart, entry.workspaceGroupWidth, entry.workspaceGroupColor
            ])
          } else {
            signatureEntries.push(["workspace-gap"])
          }
        }
        var titlesSignature = JSON.stringify(titleEntries)
        if (titlesSignature !== windowTitlesSignature) {
          windowTitles = titles
          windowTitlesSignature = titlesSignature
        }
        // Compare only fields used by delegates; window titles update separately.
        // Avoid replacing the array when an event did not change this screen.
        // Replacing it destroys and recreates every delegate (and its popups,
        // effects, and image), which is particularly noticeable with many apps.
        var signature = JSON.stringify(signatureEntries)
        if (signature === appEntriesSignature) return
        appEntriesSignature = signature
        appEntries = entries
      }

      Component.onCompleted: {
        refreshAppEntries()
        if (activeWorkspaceIsEmpty()) indicatorRevealed = true
      }

      Timer {
        id: appEntriesRefresh
        interval: 80
        repeat: false
        running: !root.service.barGrayActive
        onTriggered: screenScope.refreshAppEntries()
      }

      Timer {
        id: indicatorHide
        interval: 920
        repeat: false
        onTriggered: {
          if (screenScope.edgeHovered || screenScope.indicatorHovered || screenScope.popupMenuOpen) return
          if (screenScope.activeWorkspaceIsEmpty()) {
            screenScope.indicatorRevealed = true
            return
          }
          screenScope.indicatorRevealed = false
        }
      }

      Connections {
        target: Hyprland
        function onRawEvent(event) {
          var name = event ? String(event.name) : ""
          if (root.service.barGrayActive) return

          if (["activewindow", "activewindowv2", "workspace", "workspacev2",
               "focusedmon", "focusedmonv2"].indexOf(name) >= 0
              && screenScope.eventTargetsScreen(event, name)) {
            screenScope.indicatorRevealed = true
            screenScope.updateIndicatorReveal()
          }

          if (["openwindow", "closewindow", "movewindow", "movewindowv2",
               "moveworkspace", "moveworkspacev2", "changefloatingmode",
               "windowtitle", "renameworkspace", "workspace", "workspacev2"].indexOf(name) >= 0)
            appEntriesRefresh.restart()
        }
      }

      Connections {
        target: root.service
        function onBarGrayActiveChanged() {
          appEntriesRefresh.stop()
          screenScope.refreshAppEntries()
        }
      }

      PanelWindow {
        id: appEdgeIndicator
        screen: screenScope.modelData
        // Keep the launcher available even when this screen has no open apps.
        visible: !root.service.barGrayActive
        color: "transparent"
        implicitWidth: screenScope.modelData.width
        implicitHeight: screenScope.indicatorRevealed ? 56 : 40
        Behavior on implicitHeight {
          NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.aboveWindows: true
        WlrLayershell.namespace: "omarchy-open-app-edge"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { left: true; right: true; bottom: true }
        mask: Region {
          Region { item: appEdgeHotArea }
          Region { item: appIndicatorLoader.item }
        }

        Item {
          id: appEdgeHotArea
          width: screenScope.indicatorWidth() + 72
          anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
          height: screenScope.appMarkExpanded ? 30 : 3
          HoverHandler {
            id: appEdgeHover
            onHoveredChanged: {
              screenScope.edgeHovered = hovered
              screenScope.updateIndicatorReveal()
            }
          }
        }

        Loader {
          id: appIndicatorLoader
          active: !root.service.barGrayActive && screenScope.indicatorRevealed
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: screenScope.indicatorRevealed ? 0 : -34
          Behavior on anchors.bottomMargin {
            NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
          }
          sourceComponent: Component {
            Row {
              id: appIndicatorRow
              spacing: 6

              HoverHandler {
                id: appIndicatorHover
                onHoveredChanged: {
                  screenScope.indicatorHovered = hovered
                  screenScope.updateIndicatorReveal()
                }
              }

              Item {
                width: 30
                height: 38

                Rectangle {
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: 4
                  width: appGridHover.hovered ? 30 : 18
                  height: appGridHover.hovered ? 30 : 3
                  radius: appGridHover.hovered ? 6 : 1.5
                  color: appGridHover.hovered ? "#101114" : Commons.Color.accent
                  opacity: 0.95
                  Behavior on width { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  Behavior on height { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  Behavior on radius { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                }

                Grid {
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: 10
                  columns: 3
                  spacing: 2
                  opacity: appGridHover.hovered ? 1 : 0
                  Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                  Repeater {
                    model: 9
                    delegate: Rectangle {
                      width: 5
                      height: 5
                      radius: 2
                      color: Commons.Color.bar.text
                    }
                  }
                }

                HoverHandler {
                  id: appGridHover
                  cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                  acceptedButtons: Qt.LeftButton
                  onTapped: root.service.openApps()
                }

              }

              Repeater {
                model: screenScope.appEntries
                delegate: Item {
                  id: appMark
                  required property var modelData
                  property color dominantColor: root.service.dominantColorForIcon(appMark.modelData.icon)
                  readonly property bool workspaceGap: !!appMark.modelData.workspaceGap
                  readonly property bool focused: !workspaceGap
                    && appMark.modelData.key === root.service.focusedWindowAddress
                  property bool menuOpen: false
                  property bool expanded: !workspaceGap && appMarkHover.hovered
                  width: workspaceGap ? Style.space(10) : 30
                  height: 38

                  onExpandedChanged: screenScope.appMarkExpanded = expanded

                  onMenuOpenChanged: {
                    screenScope.popupMenuOpen = menuOpen
                    screenScope.updateIndicatorReveal()
                  }

                  Component.onDestruction: {
                    if (expanded) screenScope.appMarkExpanded = false
                    if (menuOpen) {
                      screenScope.popupMenuOpen = false
                      screenScope.updateIndicatorReveal()
                    }
                  }

                  Image {
                    id: appIcon
                    z: 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    width: 28
                    height: 28
                    source: appMark.modelData.icon || ""
                    sourceSize: Qt.size(64, 64)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    opacity: appMark.expanded ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                    visible: !appMark.workspaceGap
                    onStatusChanged: {
                      if (status !== Image.Ready) return
                      if (root.service.hasDominantColorForIcon(appMark.modelData.icon))
                        appMark.dominantColor = root.service.dominantColorForIcon(appMark.modelData.icon)
                      else
                        colorSampler.requestPaint()
                    }
                  }

                  Canvas {
                    id: colorSampler
                    width: 8
                    height: 8
                    visible: false
                    onPaint: {
                      if (appMark.workspaceGap || appIcon.status !== Image.Ready) return
                      var ctx = getContext("2d")
                      ctx.clearRect(0, 0, width, height)
                      ctx.drawImage(appIcon, 0, 0, width, height)
                      var pixels = ctx.getImageData(0, 0, width, height).data
                      var r = 0, g = 0, b = 0, count = 0
                      for (var i = 0; i < pixels.length; i += 4) {
                        if (pixels[i + 3] < 48) continue
                        r += pixels[i]; g += pixels[i + 1]; b += pixels[i + 2]; count++
                      }
                      if (count) {
                        var color = Qt.rgba(r / count / 255, g / count / 255, b / count / 255, 1)
                        root.service.cacheDominantColor(appMark.modelData.icon, color)
                        appMark.dominantColor = color
                      }
                    }
                  }

                  Rectangle {
                    parent: appEdgeIndicator.contentItem
                    visible: !appMark.workspaceGap && appMark.modelData.workspaceGroupStart
                    x: appIndicatorLoader.x + appIndicatorRow.x + appMark.x
                    y: appIndicatorLoader.y + appIndicatorRow.y + appIndicatorRow.height - 1
                    width: Number(appMark.modelData.workspaceGroupWidth) || 0
                    height: 1
                    color: appMark.modelData.workspaceGroupColor || Commons.Color.accent
                  }

                  Rectangle {
                    z: 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    width: appMark.expanded ? 30 : (appMark.focused ? 24 : 18)
                    height: appMark.expanded ? 30 : (appMark.focused ? 4 : 3)
                    radius: appMark.expanded ? 6 : (appMark.focused ? 2 : 1.5)
                    visible: !appMark.workspaceGap
                    color: appMark.expanded ? "#101114"
                      : (appMark.focused ? "#ffffff" : appMark.dominantColor)
                    opacity: 0.95
                    layer.enabled: true
                    Behavior on width { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                    Behavior on radius { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                    layer.effect: MultiEffect {
                      shadowEnabled: true
                      shadowColor: Commons.Color.accent
                      shadowBlur: appMark.focused ? 4.0 : (appMark.expanded ? 1.0 : 2.5)
                      shadowOpacity: appMark.focused ? 1.0 : 0
                      Behavior on shadowOpacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                      shadowHorizontalOffset: 0
                      shadowVerticalOffset: 0
                    }
                  }

                  HoverHandler {
                    id: appMarkHover
                    cursorShape: Qt.PointingHandCursor
                    enabled: !appMark.workspaceGap
                  }

                  PopupWindow {
                    id: appTooltipWindow
                    visible: !appMark.workspaceGap && appMarkHover.hovered
                    color: "transparent"
                    implicitWidth: appTooltipBubble.implicitWidth
                    implicitHeight: appTooltipBubble.implicitHeight
                    anchor {
                      id: appTooltipAnchor
                      window: appEdgeIndicator
                      adjustment: PopupAdjustment.Slide
                      edges: Edges.Top | Edges.Left
                      gravity: Edges.Bottom | Edges.Right
                      rect.width: 1
                      rect.height: 1
                      onAnchoring: {
                        var point = appEdgeIndicator.contentItem.mapFromItem(appMark, 0, 0)
                        appTooltipAnchor.rect.x = Math.round(point.x + appMark.width / 2 - appTooltipWindow.implicitWidth / 2)
                        appTooltipAnchor.rect.y = Math.round(point.y - appTooltipWindow.implicitHeight - Style.space(8))
                      }
                    }

                    Ui.BorderSurface {
                      id: appTooltipBubble
                      anchors.fill: parent
                      implicitWidth: appTooltipText.implicitWidth + Style.space(16)
                      implicitHeight: appTooltipText.implicitHeight + Style.space(10)
                      color: Commons.Color.tooltip.background
                      borderSpec: Border.localOrSurfaceSpec("tooltip", "border", Commons.Color.tooltip.border,
                        Commons.Color.tooltip.border, Style.normalBorderWidth)
                      radius: Style.cornerRadius

                      Text {
                        id: appTooltipText
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: String(screenScope.windowTitles[String(appMark.modelData.key || "")]
                          || appMark.modelData.name || appMark.modelData.title || appMark.modelData.key || "")
                        color: Commons.Color.tooltip.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.bodySmall
                      }
                    }
                  }

                  PopupWindow {
                    id: appContextMenu
                    visible: appMark.menuOpen
                    color: "transparent"
                    implicitWidth: appContextCard.implicitWidth
                    implicitHeight: appContextCard.implicitHeight
                    anchor {
                      id: appContextAnchor
                      window: appEdgeIndicator
                      adjustment: PopupAdjustment.Slide
                      edges: Edges.Top | Edges.Left
                      gravity: Edges.Bottom | Edges.Right
                      rect.width: 1
                      rect.height: 1
                      onAnchoring: {
                        var point = appEdgeIndicator.contentItem.mapFromItem(appMark, 0, 0)
                        appContextAnchor.rect.x = Math.round(point.x + appMark.width / 2 - appContextMenu.implicitWidth / 2)
                        appContextAnchor.rect.y = Math.round(point.y - appContextMenu.implicitHeight - Style.space(8))
                      }
                    }

                    Ui.BorderSurface {
                      id: appContextCard
                      anchors.fill: parent
                      implicitWidth: Style.space(132)
                      implicitHeight: Style.space(110)
                      padding: Style.space(6)
                      radius: Style.cornerRadius
                      color: Commons.Color.popups.background
                      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)

                      Column {
                        anchors.fill: parent
                        anchors.margins: appContextCard.padding
                        spacing: Style.space(4)

                        Ui.Button {
                          width: parent.width
                          height: Style.space(30)
                          text: "Focus"
                          foreground: Commons.Color.popups.text
                          onClicked: {
                            root.service.focusApp(appMark.modelData.key)
                            appMark.menuOpen = false
                          }
                        }

                        Ui.Button {
                          width: parent.width
                          height: Style.space(30)
                          text: "Move to next workspace"
                          foreground: Commons.Color.popups.text
                          onClicked: {
                            root.service.moveAppToNextWorkspace(appMark.modelData.key)
                            appMark.menuOpen = false
                          }
                        }

                        Ui.Button {
                          width: parent.width
                          height: Style.space(30)
                          text: "Close window"
                          foreground: Commons.Color.popups.text
                          onClicked: {
                            root.service.closeAppWindow(appMark.modelData.key)
                            appMark.menuOpen = false
                          }
                        }
                      }
                    }
                  }

                  HyprlandFocusGrab {
                    active: appMark.menuOpen
                    windows: [appContextMenu]
                    onCleared: appMark.menuOpen = false
                  }

                  TapHandler {
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    enabled: !appMark.workspaceGap
                    onTapped: function(eventPoint, button) {
                      if (button === Qt.RightButton) {
                        appMark.menuOpen = true
                        return
                      }
                      root.service.focusApp(appMark.modelData.key)
                    }
                    onDoubleTapped: function(eventPoint, button) {
                      if (button === Qt.LeftButton) root.service.launchApp(appMark.modelData.appId)
                    }
                  }
                }
              }

              Item {
                visible: screenScope.appEntries.length > 0
                width: visible ? Style.space(4) : 0
                height: 1
              }

              Item {
                id: nextWorkspaceMark
                width: 30
                height: 38
                property bool expanded: nextWorkspaceHover.hovered

                Rectangle {
                  parent: appEdgeIndicator.contentItem
                  x: appIndicatorLoader.x + appIndicatorRow.x + nextWorkspaceMark.x
                  y: appIndicatorLoader.y + appIndicatorRow.y + appIndicatorRow.height - 1
                  width: nextWorkspaceMark.width
                  height: 1
                  color: Commons.Color.accent
                }

                Rectangle {
                  z: 0
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: 4
                  width: nextWorkspaceMark.expanded ? 30 : 18
                  height: nextWorkspaceMark.expanded ? 30 : 3
                  radius: nextWorkspaceMark.expanded ? 6 : 1.5
                  color: nextWorkspaceMark.expanded ? "#101114" : Commons.Color.accent
                  opacity: 0.95
                  Behavior on width { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  Behavior on height { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  Behavior on radius { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                }

                HoverHandler {
                  id: nextWorkspaceHover
                  cursorShape: Qt.PointingHandCursor
                }

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "+"
                  color: Commons.Color.bar.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.heading
                  opacity: nextWorkspaceMark.expanded ? 1 : 0
                  Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                }

                TapHandler {
                  acceptedButtons: Qt.LeftButton
                  onTapped: root.service.focusNextEmptyWorkspace(screenScope.modelData)
                }
              }
            }
          }
        }
      }
    }
  }
}
