import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.lukaswestholt.chezmoi-status"
  ipcTarget: "io.github.lukaswestholt.chezmoi-status"

  property bool installed: true
  property bool refreshing: false
  property bool applyBusy: false
  property bool pushBusy: false
  property string addingPath: ""
  property bool diffLoading: false
  property bool diffVisible: false
  property string diffOutput: ""
  property string lastError: ""
  property var entries: []
  property bool entriesTruncated: false

  property bool hasUpstream: false
  property int sourceAhead: 0
  property int sourceBehind: 0

  readonly property var pendingEntries: entries.filter(function(e) { return e.pending !== " " })
  readonly property var driftEntries: entries.filter(function(e) { return e.drift !== " " })
  readonly property int pendingCount: pendingEntries.length
  readonly property int totalIssues: pendingCount + driftEntries.length + (hasUpstream ? sourceAhead : 0)
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 5, 3600)
  readonly property int maxErrorChars: 4000
  readonly property int maxDiffChars: 100000

  readonly property color dimForeground: bar ? Qt.darker(bar.foreground, 1.55) : Color.foreground
  readonly property color urgentColor: bar ? bar.urgent : Color.urgent
  readonly property bool showBadge: !installed || lastError !== "" || totalIssues > 0
  readonly property string badgeGlyph: (!installed || lastError !== "") ? "!" : String(totalIssues)
  readonly property color badgeColor: (!installed || lastError !== "") ? urgentColor : (bar ? bar.foreground : Color.foreground)
  readonly property string statusHeadline: {
    if (!installed) return "chezmoi CLI not found"
    if (lastError !== "") return "Status check failed"
    if (totalIssues === 0) return "Up to date"
    var parts = []
    if (pendingCount > 0) parts.push(pendingCount + (pendingCount === 1 ? " change pending" : " changes pending"))
    if (driftEntries.length > 0) parts.push(driftEntries.length + (driftEntries.length === 1 ? " local edit" : " local edits"))
    if (hasUpstream && sourceAhead > 0) parts.push(sourceAhead + (sourceAhead === 1 ? " commit unpushed" : " commits unpushed"))
    return parts.join(", ")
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
      runGitStatus()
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

  function runGitStatus() {
    if (gitStatusProcess.running) return
    gitStatusProcess.command = ["chezmoi", "git", "--", "status", "--porcelain=v2", "--branch"]
    gitStatusProcess.running = true
  }

  function applyChanges() {
    if (applyBusy || !installed) return
    applyBusy = true
    applyProcess.command = ["chezmoi", "apply"]
    applyProcess.running = true
  }

  function addPath(path) {
    if (addingPath !== "" || !installed || String(path || "") === "") return
    addingPath = path
    addProcess.command = ["chezmoi", "add", path]
    addProcess.running = true
  }

  function pushSource() {
    if (pushBusy || !installed || !hasUpstream || sourceAhead === 0) return
    pushBusy = true
    pushProcess.command = ["chezmoi", "git", "--", "push"]
    pushProcess.running = true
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

  GuardedProcess {
    id: whichProcess
    running: false
    command: []
    timeoutMs: 5000
    onExited: function(exitCode) {
      root.installed = exitCode === 0 && !whichProcess.truncated
      if (root.installed) {
        root.lastError = ""
        root.runStatus()
        root.runGitStatus()
      } else {
        root.refreshing = false
        root.lastError = "chezmoi CLI not installed or not on PATH."
        root.entries = []
        root.entriesTruncated = false
        root.hasUpstream = false
        root.sourceAhead = 0
        root.sourceBehind = 0
      }
    }
  }

  GuardedProcess {
    id: statusProcess
    running: false
    command: []
    timeoutMs: 15000
    maxChars: 100000
    onExited: function(exitCode) {
      root.refreshing = false
      if (statusProcess.timedOut) {
        root.lastError = "chezmoi status timed out."
      } else if (statusProcess.overflowed) {
        root.lastError = "chezmoi status produced too much output; aborted."
      } else if (exitCode === 0) {
        var parsed = Model.parseStatus(statusProcess.stdoutText)
        root.entries = parsed.entries
        root.entriesTruncated = parsed.truncated
        root.lastError = ""
      } else {
        root.lastError = Model.clamp(statusProcess.stderrText || "chezmoi status failed", root.maxErrorChars).text.trim()
      }
    }
  }

  GuardedProcess {
    id: gitStatusProcess
    running: false
    command: []
    timeoutMs: 15000
    maxChars: 20000
    onExited: function(exitCode) {
      if (exitCode === 0 && !gitStatusProcess.truncated) {
        var parsed = Model.parseBranchStatus(gitStatusProcess.stdoutText)
        root.hasUpstream = parsed.hasUpstream
        root.sourceAhead = parsed.ahead
        root.sourceBehind = parsed.behind
      } else {
        root.hasUpstream = false
        root.sourceAhead = 0
        root.sourceBehind = 0
      }
    }
  }

  GuardedProcess {
    id: applyProcess
    running: false
    command: []
    timeoutMs: 60000
    maxChars: 200000
    onExited: function(exitCode) {
      root.applyBusy = false
      if (applyProcess.timedOut) {
        root.lastError = "chezmoi apply timed out."
      } else if (applyProcess.overflowed) {
        root.lastError = "chezmoi apply produced too much output; aborted."
      } else if (exitCode !== 0) {
        root.lastError = Model.clamp(applyProcess.stderrText || "chezmoi apply failed", root.maxErrorChars).text.trim()
      }
      root.runStatus()
    }
  }

  GuardedProcess {
    id: addProcess
    running: false
    command: []
    timeoutMs: 30000
    maxChars: 50000
    onExited: function(exitCode) {
      root.addingPath = ""
      if (addProcess.timedOut) {
        root.lastError = "chezmoi add timed out."
      } else if (addProcess.overflowed) {
        root.lastError = "chezmoi add produced too much output; aborted."
      } else if (exitCode !== 0) {
        root.lastError = Model.clamp(addProcess.stderrText || "chezmoi add failed", root.maxErrorChars).text.trim()
      }
      root.refresh()
    }
  }

  GuardedProcess {
    id: pushProcess
    running: false
    command: []
    timeoutMs: 30000
    maxChars: 50000
    onExited: function(exitCode) {
      root.pushBusy = false
      if (pushProcess.timedOut) {
        root.lastError = "chezmoi git push timed out."
      } else if (pushProcess.overflowed) {
        root.lastError = "chezmoi git push produced too much output; aborted."
      } else if (exitCode !== 0) {
        root.lastError = Model.clamp(pushProcess.stderrText || "chezmoi git push failed", root.maxErrorChars).text.trim()
      }
      root.runGitStatus()
    }
  }

  GuardedProcess {
    id: diffProcess
    running: false
    command: []
    timeoutMs: 20000
    maxChars: 300000
    onExited: function(exitCode) {
      root.diffLoading = false
      if (diffProcess.timedOut) {
        root.diffOutput = "chezmoi diff timed out."
      } else if (diffProcess.overflowed) {
        root.diffOutput = "Diff output was too large to display safely; aborted."
      } else if (exitCode === 0) {
        var text = diffProcess.stdoutText.trim()
        root.diffOutput = Model.clamp(text !== "" ? text : "No differences.", root.maxDiffChars).text
      } else {
        root.diffOutput = Model.clamp(diffProcess.stderrText || "chezmoi diff failed", root.maxErrorChars).text.trim()
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    iconComponent: Component {
      ChezmoiBarIcon { iconSize: Style.space(16) }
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
                ChezmoiHeroIcon { iconSize: Style.font.display }
              }
            }
          }

          Text {
            visible: root.lastError !== ""
            width: parent.width
            text: root.lastError
            textFormat: Text.PlainText
            color: root.urgentColor
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Text {
            visible: root.entriesTruncated
            width: parent.width
            text: "Showing first " + root.entries.length + " changes — output truncated."
            textFormat: Text.PlainText
            color: root.dimForeground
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

            Button {
              Layout.fillWidth: true
              text: "Refresh"
              bordered: true
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              enabled: !root.refreshing
              onClicked: root.refresh()
            }

            Button {
              Layout.fillWidth: true
              text: "Diff"
              bordered: true
              tooltipText: "Show chezmoi diff"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              enabled: root.installed && !root.diffLoading
              onClicked: root.loadDiff()
            }

            Button {
              Layout.fillWidth: true
              text: "Apply"
              bordered: true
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
              model: root.pendingEntries
              RowLayout {
                required property var modelData
                width: column.width
                spacing: Style.space(8)

                Text {
                  text: Model.codeGlyph(modelData.pending)
                  textFormat: Text.PlainText
                  color: root.barForeground
                  font.family: root.bar ? root.bar.fontFamily : Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                Text {
                  Layout.fillWidth: true
                  text: modelData.path
                  textFormat: Text.PlainText
                  color: root.barForeground
                  font.family: root.bar ? root.bar.fontFamily : Style.font.family
                  font.pixelSize: Style.font.body
                  elide: Text.ElideMiddle
                }
              }
            }
          }

          PanelSeparator {
            visible: root.driftEntries.length > 0
            foreground: root.barForeground
          }

          Column {
            visible: root.driftEntries.length > 0
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: "LOCAL EDITS (NOT TRACKED YET)"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            }

            Repeater {
              model: root.driftEntries
              RowLayout {
                required property var modelData
                width: column.width
                spacing: Style.space(8)

                Text {
                  Layout.fillWidth: true
                  text: modelData.path
                  textFormat: Text.PlainText
                  color: root.barForeground
                  font.family: root.bar ? root.bar.fontFamily : Style.font.family
                  font.pixelSize: Style.font.body
                  elide: Text.ElideMiddle
                }

                Button {
                  text: "Add"
                  bordered: true
                  tooltipText: "chezmoi add " + modelData.path
                  foreground: root.barForeground
                  fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                  enabled: root.addingPath === ""
                  onClicked: root.addPath(modelData.path)
                }
              }
            }
          }

          Text {
            visible: root.installed && root.lastError === "" && root.totalIssues === 0
            width: parent.width
            text: "Everything chezmoi manages is up to date."
            textFormat: Text.PlainText
            color: root.dimForeground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.body
          }

          PanelSeparator {
            visible: root.hasUpstream
            foreground: root.barForeground
          }

          Column {
            visible: root.hasUpstream
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: "SOURCE REPO"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            }

            RowLayout {
              width: parent.width
              spacing: Style.space(8)

              Text {
                Layout.fillWidth: true
                text: {
                  if (root.sourceAhead === 0 && root.sourceBehind === 0) return "Up to date with remote."
                  var parts = []
                  if (root.sourceAhead > 0) parts.push(root.sourceAhead + (root.sourceAhead === 1 ? " commit ahead" : " commits ahead"))
                  if (root.sourceBehind > 0) parts.push(root.sourceBehind + (root.sourceBehind === 1 ? " commit behind" : " commits behind"))
                  return parts.join(", ") + "."
                }
                textFormat: Text.PlainText
                color: root.barForeground
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: Style.font.body
                wrapMode: Text.WordWrap
              }

              Button {
                text: "Push"
                bordered: true
                tooltipText: "chezmoi git -- push"
                foreground: root.barForeground
                fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                enabled: root.sourceAhead > 0 && !root.pushBusy
                onClicked: root.pushSource()
              }
            }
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
              textFormat: Text.PlainText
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

  // Wraps every chezmoi/git invocation with a hard wall-clock deadline and
  // an output-size ceiling, so a stuck helper, an interactive auth prompt,
  // a huge managed tree, or a hostile local config/executable can't block
  // or exhaust the long-lived shared shell process. On either limit being
  // hit the child is force-killed (SIGKILL) and the caller's onExited sees
  // timedOut/overflowed instead of treating partial output as complete.
  component GuardedProcess: Process {
    id: guarded
    property int timeoutMs: 15000
    property int maxChars: 200000
    property bool timedOut: false
    property bool overflowed: false
    readonly property bool truncated: timedOut || overflowed
    readonly property string stdoutText: stdoutCollector.text
    readonly property string stderrText: stderrCollector.text

    stdout: StdioCollector {
      id: stdoutCollector
      waitForEnd: true
      onDataChanged: if (!guarded.overflowed && text.length > guarded.maxChars) {
        guarded.overflowed = true
        guarded.signal(9)
      }
    }

    stderr: StdioCollector {
      id: stderrCollector
      waitForEnd: true
      onDataChanged: if (!guarded.overflowed && text.length > guarded.maxChars) {
        guarded.overflowed = true
        guarded.signal(9)
      }
    }

    property Timer watchdog: Timer {
      interval: guarded.timeoutMs
      repeat: false
      onTriggered: {
        guarded.timedOut = true
        guarded.signal(9)
      }
    }

    onRunningChanged: {
      if (running) {
        timedOut = false
        overflowed = false
        watchdog.restart()
      } else {
        watchdog.stop()
      }
    }
  }

  // Bar icon: a monochrome silhouette (no background disc) tinted to the
  // bar's own foreground, the same recoloring approach the built-in tray
  // uses for symbolic icons, so it sits flush with the rest of the bar.
  component ChezmoiBarIcon: Item {
    id: chezmoiBarIcon
    property real iconSize: Style.space(14)
    width: iconSize
    height: iconSize
    implicitWidth: iconSize
    implicitHeight: iconSize

    Image {
      id: barIconImage
      anchors.fill: parent
      source: Qt.resolvedUrl("icon-mono.png")
      fillMode: Image.PreserveAspectFit
      smooth: true
      visible: false
      layer.enabled: true
    }

    MultiEffect {
      anchors.fill: barIconImage
      source: barIconImage
      colorization: 1.0
      colorizationColor: root.bar ? root.bar.foreground : Color.foreground
      opacity: root.showBadge ? 1.0 : 0.55
    }

    Rectangle {
      id: badge
      visible: root.showBadge
      readonly property real badgeSize: Math.max(chezmoiBarIcon.iconSize * 0.5, badgeLabel.implicitWidth + Style.space(3))
      width: badgeSize
      height: chezmoiBarIcon.iconSize * 0.5
      radius: height / 2
      color: root.badgeColor
      anchors.right: parent.right
      anchors.bottom: parent.bottom

      Text {
        id: badgeLabel
        anchors.centerIn: parent
        text: root.badgeGlyph
        textFormat: Text.PlainText
        color: Color.background
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: badge.height * 0.72
        font.bold: true
      }
    }
  }

  // Panel hero icon: chezmoi's full-color logo, unrecolored.
  component ChezmoiHeroIcon: Item {
    property real iconSize: Style.font.display
    width: iconSize
    height: iconSize
    implicitWidth: iconSize
    implicitHeight: iconSize

    Image {
      anchors.fill: parent
      source: Qt.resolvedUrl("icon.png")
      fillMode: Image.PreserveAspectFit
      smooth: true
    }
  }
}
