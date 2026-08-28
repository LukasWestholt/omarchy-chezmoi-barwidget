import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.lukaswestholt.chezmoi-status"
  ipcTarget: "io.github.lukaswestholt.chezmoi-status"
  manageIpc: false

  property bool installed: true
  property bool refreshing: false
  property bool applyBusy: false
  property bool diffLoading: false
  property bool diffVisible: false
  property string diffOutput: ""
  property string lastError: ""
  property var entries: []

  readonly property int pendingCount: entries.length
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 5, 3600)

  readonly property color dimForeground: bar ? Qt.darker(bar.foreground, 1.55) : Color.foreground
  readonly property color urgentColor: bar ? bar.urgent : Color.urgent
  readonly property color iconColor: {
    if (!installed || lastError !== "") return urgentColor
    if (pendingCount === 0) return dimForeground
    return bar ? bar.foreground : Color.foreground
  }
  readonly property string badgeText: {
    if (!installed || lastError !== "") return ""
    if (pendingCount === 0) return ""
    return " " + pendingCount
  }
  readonly property string statusHeadline: {
    if (!installed) return "chezmoi CLI not found"
    if (lastError !== "") return "Status check failed"
    if (pendingCount === 0) return "Up to date"
    return pendingCount + (pendingCount === 1 ? " change pending" : " changes pending")
  }

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    if (n < min) n = min
    if (n > max) n = max
    return n
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root, direction)
    return false
  }

  function refresh() {
    if (installed) {
      runStatus()
    } else if (!whichProcess.running) {
      whichProcess.command = ["which", "chezmoi"]
      whichProcess.running = true
    }
  }

  function runStatus() {
    if (statusProcess.running) return
    refreshing = true
    statusProcess.command = ["chezmoi", "status"]
    statusProcess.running = true
  }

  function applyChanges() {
    if (applyBusy || !installed) return
    applyBusy = true
    applyProcess.command = ["chezmoi", "apply"]
    applyProcess.running = true
  }

  function loadDiff() {
    diffVisible = true
    if (diffProcess.running || !installed) return
    diffLoading = true
    diffProcess.command = ["chezmoi", "diff"]
    diffProcess.running = true
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: refresh()
  onOpenedChanged: if (opened) { diffVisible = false; refresh() }

  Timer {
    id: refreshTimer
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: whichProcess
    running: false
    command: []
    onExited: function(exitCode) {
      root.installed = exitCode === 0
      if (root.installed) {
        root.lastError = ""
        root.runStatus()
      } else {
        root.refreshing = false
        root.lastError = "chezmoi CLI not installed or not on PATH."
        root.entries = []
      }
    }
  }

  Process {
    id: statusProcess
    running: false
    command: []
    stdout: StdioCollector { id: statusStdout; waitForEnd: true }
    stderr: StdioCollector { id: statusStderr; waitForEnd: true }
    onExited: function(exitCode) {
      root.refreshing = false
      if (exitCode === 0) {
        root.entries = Model.parseStatus(statusStdout.text)
        root.lastError = ""
      } else {
        root.lastError = String(statusStderr.text || "chezmoi status failed").trim()
      }
    }
  }

  Process {
    id: applyProcess
    running: false
    command: []
    stdout: StdioCollector { id: applyStdout; waitForEnd: true }
    stderr: StdioCollector { id: applyStderr; waitForEnd: true }
    onExited: function(exitCode) {
      root.applyBusy = false
      if (exitCode !== 0)
        root.lastError = String(applyStderr.text || "chezmoi apply failed").trim()
      root.runStatus()
    }
  }

  Process {
    id: diffProcess
    running: false
    command: []
    stdout: StdioCollector { id: diffStdout; waitForEnd: true }
    stderr: StdioCollector { id: diffStderr; waitForEnd: true }
    onExited: function(exitCode) {
      root.diffLoading = false
      if (exitCode === 0) {
        var text = String(diffStdout.text || "").trim()
        root.diffOutput = text !== "" ? text : "No differences."
      } else {
        root.diffOutput = String(diffStderr.text || "chezmoi diff failed").trim()
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    iconComponent: Component {
      Text {
        text: root.badgeText
        color: root.iconColor
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.icon
        anchors.centerIn: parent
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.MiddleButton) root.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(480))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          Item {
            width: parent.width
            implicitHeight: hero.implicitHeight

            PanelHero {
              id: hero
              width: parent.width
              title: "Chezmoi"
              meta: root.statusHeadline
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              iconComponent: Component {
                Text {
                  text: root.badgeText
                  color: root.iconColor
                  font.family: root.bar ? root.bar.fontFamily : Style.font.family
                  font.pixelSize: Style.font.display
                }
              }
            }
          }

          Text {
            visible: root.lastError !== ""
            width: parent.width
            text: root.lastError
            color: root.urgentColor
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          PanelSeparator {
            foreground: root.barForeground
          }

          RowLayout {
            width: parent.width
            spacing: Style.space(8)

            PanelActionButton {
              iconText: ""
              tooltipText: "Refresh"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              enabled: !root.refreshing
              onClicked: root.refresh()
            }

            PanelActionButton {
              iconText: ""
              tooltipText: "Show diff"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              enabled: root.installed && !root.diffLoading
              onClicked: root.loadDiff()
            }

            PanelActionButton {
              iconText: ""
              tooltipText: "Apply pending changes"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              enabled: root.installed && root.pendingCount > 0 && !root.applyBusy
              onClicked: root.applyChanges()
            }
          }

          PanelSeparator {
            visible: root.pendingCount > 0
            foreground: root.barForeground
          }

          Column {
            visible: root.pendingCount > 0
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: "PENDING CHANGES"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            }

            Repeater {
              model: root.entries
              RowLayout {
                required property var modelData
                width: column.width
                spacing: Style.space(8)

                Text {
                  text: Model.codeGlyph(modelData.pending)
                  color: root.barForeground
                  font.family: root.bar ? root.bar.fontFamily : Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                Text {
                  Layout.fillWidth: true
                  text: modelData.path
                  color: root.barForeground
                  font.family: root.bar ? root.bar.fontFamily : Style.font.family
                  font.pixelSize: Style.font.body
                  elide: Text.ElideMiddle
                }
              }
            }
          }

          Text {
            visible: root.installed && root.lastError === "" && root.pendingCount === 0
            width: parent.width
            text: "Everything chezmoi manages is up to date."
            color: root.dimForeground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.body
          }

          PanelSeparator {
            visible: root.diffVisible
            foreground: root.barForeground
          }

          Column {
            visible: root.diffVisible
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: "DIFF"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            }

            Text {
              width: parent.width
              text: root.diffLoading ? "Running chezmoi diff…" : root.diffOutput
              color: root.dimForeground
              font.family: "monospace"
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WrapAnywhere
            }
          }
        }
      }
    }
  }
}
