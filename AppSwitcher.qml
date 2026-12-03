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

      function refreshAppEntries() {
        if (root.service.barGrayActive) {
          appEntries = []
          return
        }
        appEntries = root.service.runningAppsForScreen(modelData)
      }

      Component.onCompleted: refreshAppEntries()

      Timer {
        interval: 350
        repeat: false
        running: !root.service.barGrayActive
        onTriggered: screenScope.refreshAppEntries()
      }

      Timer {
        id: appEntriesRefresh
        interval: 80
        repeat: false
        running: !root.service.barGrayActive
        onTriggered: screenScope.refreshAppEntries()
      }

      Connections {
        target: Hyprland
        function onRawEvent(event) {
          var name = event ? String(event.name) : ""
          if (!root.service.barGrayActive && ["openwindow", "closewindow", "movewindow", "movewindowv2",
               "moveworkspace", "moveworkspacev2", "changefloatingmode",
               "windowtitle", "renameworkspace"].indexOf(name) >= 0)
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
        visible: !root.service.barGrayActive && screenScope.appEntries.length > 0
        color: "transparent"
        implicitWidth: screenScope.modelData.width
        implicitHeight: 40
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
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
          height: 1
          HoverHandler {
            id: appEdgeHover
          }
        }

        Loader {
          id: appIndicatorLoader
          active: !root.service.barGrayActive
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          sourceComponent: Component {
            Row {
              id: appIndicatorRow
              spacing: 6
          Repeater {
            id: appRepeater
            model: screenScope.appEntries
            delegate: Item {
              id: appMark
              required property var modelData
              property color dominantColor: "#9aa0a6"
              readonly property bool workspaceGap: !!appMark.modelData.workspaceGap
              readonly property bool focused: !workspaceGap
                && appMark.modelData.windowAddresses.indexOf(root.service.focusedWindowAddress) >= 0
              property bool appHovered: false
              property bool menuOpen: false
              property bool expanded: !workspaceGap && (appHovered || (focused && appEdgeHover.hovered))
              width: workspaceGap ? Style.space(10) : 30
              height: 38

              Image {
                id: appIcon
                z: 1
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: 20
                height: 20
                source: appMark.modelData.icon
                sourceSize: Qt.size(64, 64)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                opacity: appMark.expanded ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                visible: !appMark.workspaceGap
                onStatusChanged: if (status === Image.Ready) colorSampler.requestPaint()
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
                  if (count) appMark.dominantColor = Qt.rgba(r / count / 255, g / count / 255, b / count / 255, 1)
                }
              }

              Rectangle {
                parent: appEdgeIndicator.contentItem
                visible: !appMark.workspaceGap && appMark.modelData.workspaceGroupStart
                x: appIndicatorLoader.x + appIndicatorRow.x + appMark.x
                y: appIndicatorLoader.y + appIndicatorRow.y + appIndicatorRow.height - 1
                width: appMark.modelData.workspaceGroupWidth
                height: 1
                color: appMark.modelData.workspaceGroupColor
              }

              Rectangle {
                id: appStrip
                z: 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                width: appMark.expanded ? 22 : 18
                height: appMark.expanded ? 22 : 3
                radius: appMark.expanded ? 4 : 1.5
                visible: !appMark.workspaceGap
                color: appMark.dominantColor
                opacity: 0.95
                layer.enabled: true
                Behavior on width { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                Behavior on radius { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                layer.effect: MultiEffect {
                  shadowEnabled: true
                  shadowColor: Commons.Color.accent
                  shadowBlur: appMark.expanded ? 1.0 : 2.5
                  shadowOpacity: appMark.focused ? (appMark.expanded ? 0.9 : 1.0) : 0
                  Behavior on shadowOpacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                  shadowHorizontalOffset: 0
                  shadowVerticalOffset: 0
                }
              }

              HoverHandler {
                cursorShape: Qt.PointingHandCursor
                enabled: !appMark.workspaceGap
                onHoveredChanged: appMark.appHovered = hovered
              }

              PopupWindow {
                id: appTooltipWindow
                visible: !appMark.workspaceGap && appMark.appHovered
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
                    appTooltipAnchor.rect.y = Math.round(point.y - appTooltipWindow.implicitHeight - Style.space(8) + Style.space(17))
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
                    text: appMark.modelData.title || appMark.modelData.key
                    color: Commons.Color.tooltip.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                  }
                }
              }

              PopupWindow {
                id: appContextMenu
                visible: appMark.menuOpen
                onVisibleChanged: {
                }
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
                  implicitHeight: Style.space(76)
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
                        root.service.focusApp(appMark.modelData.key, appMark.modelData.workspaceId)
                        appMark.menuOpen = false
                      }
                    }

                    Ui.Button {
                      width: parent.width
                      height: Style.space(30)
                      text: "Close window"
                      foreground: Commons.Color.popups.text
                      onClicked: {
                        root.service.closeAppWindow(appMark.modelData.key, appMark.modelData.workspaceId)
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
                  root.service.focusApp(appMark.modelData.key, appMark.modelData.workspaceId)
                }
                onDoubleTapped: function(eventPoint, button) {
                  if (button === Qt.LeftButton) root.service.launchApp(appMark.modelData.key)
                }
              }
            }
              }
            }
          }
        }
      }
    }
  }
}
