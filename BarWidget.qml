import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "kevin.maki-watch"
  ipcTarget: "maki-watch"

  property var items: []
  property var workerInfo: null
  property var countsInfo: ({})
  property bool editing: false
  property int editIndex: -1
  property string formName: ""
  property string formCwd: ""
  property string formRepo: ""
  property string formYunxiaoMcpToken: ""
  property string formMimoTtsToken: ""
  property string formYunxiaoProjectId: ""

  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string pluginDir: homeDir + "/.config/omarchy/plugins/kevin.maki-watch"
  readonly property string configPath: homeDir + "/.config/omarchy/maki-watch.json"
  readonly property string trayCtlPath: homeDir + "/.hc-agents/worker/tray_ctl.bb"

  function clean(value) {
    var s = String(value === null || value === undefined ? "" : value)
    s = s.replace(/[<>&"'\n\r\t]/g, " ").replace(/\s+/g, " ").trim().slice(0, 120)
    return s === "" ? "--" : s
  }

  function shellQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'"
  }

  function configCmd() {
    return "python3 " + shellQuote(pluginDir + "/config.py")
  }

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function summaryText() {
    var list = root.items || []
    if (list.length === 0) return "No maki projects"
    var running = 0
    var pending = 0
    var manual = 0
    for (var i = 0; i < list.length; i++) {
      if (list[i].running) running++
      if (list[i].runState === "permission_pending") pending++
      if (list[i].manualLocked) manual++
    }
    var msg = running + "/" + list.length + " online"
    if (pending > 0) msg += " · " + pending + " 待审批"
    if (manual > 0) msg += " · " + manual + " 接管"
    return msg
  }

  function barGlyph() {
    var c = root.countsInfo || ({})
    if ((c.permission_pending || 0) > 0) return "󰀦"
    if ((c.stalled || 0) > 0) return "󰔟"
    if ((c.running || 0) > 0) return "󰚩"
    return "󰆍"
  }

  function dotColor(item) {
    if (item.runState === "permission_pending") return "#ff9e64"
    if (item.runState === "stalled" || item.runState === "error") return "#f7768e"
    if (item.manualLocked || item.runState === "paused_manual") return "#e0af68"
    if (item.runState === "running") return "#7dcfff"
    if (item.running) return "#7bd88f"
    return Qt.darker(root.barForeground, 1.7)
  }

  function badgeText(item) {
    if (item.managedBy !== "hc-agents") return "LOCAL"
    if (item.manualLocked) return "人工接管"
    if (item.runState === "permission_pending") return "待审批"
    if (item.runState === "stalled") return "疑似卡死"
    if (item.runState === "running") return "执行中"
    if (item.serviceActive) return "HC·" + String(item.protocolMode || "acp").toUpperCase()
    return "已停止"
  }

  function runTrayAction(args, closePanel) {
    actionProc.command = ["bb", root.trayCtlPath].concat(args)
    actionProc.running = true
    if (closePanel) root.close()
  }

  function openPortal() {
    var url = (root.workerInfo && root.workerInfo.server_url) ? String(root.workerInfo.server_url) : "http://192.168.1.179:3388"
    openProc.command = ["xdg-open", url]
    openProc.running = true
    root.close()
  }

  function launchProject(item) {
    if (item.managedBy === "hc-agents" && item.agentKey) {
      root.runTrayAction(["watch", String(item.agentKey)], true)
    } else if (item.configIndex >= 0) {
      launchProc.command = [pluginDir + "/launch.sh", String(item.configIndex)]
      launchProc.running = true
      root.close()
    } else {
      root.openWindow(item.window)
    }
  }

  function openWindow(windowName) {
    openProc.command = ["bash", "-lc",
      "tmux has-session -t maki 2>/dev/null && tmux select-window -t " + shellQuote("maki:" + windowName) + " 2>/dev/null; " +
      "setsid omarchy-launch-or-focus-tui --app-id=org.omarchy.maki tmux attach-session -t maki >/dev/null 2>&1 < /dev/null &"]
    openProc.running = true
    root.close()
  }

  function pickDirectory() {
    if (pickDirProc.running) return
    var startDir = String(root.formCwd || "").trim()
    if (!startDir) startDir = root.homeDir + "/"
    pickDirProc.command = ["zenity", "--file-selection", "--directory",
      "--title=选择项目目录", "--filename=" + startDir]
    pickDirProc.running = true
  }

  function loadTokensFromEnv() {
    if (!envProc.running) envProc.running = true
  }

  function startAdd() {
    root.editIndex = -1
    root.formName = ""
    root.formCwd = ""
    root.formRepo = ""
    root.formYunxiaoMcpToken = ""
    root.formMimoTtsToken = ""
    root.formYunxiaoProjectId = ""
    root.editing = true
    root.loadTokensFromEnv()
  }

  function startEdit(item) {
    root.editIndex = item.configIndex
    root.formName = item.name || ""
    root.formCwd = item.cwd || ""
    root.formRepo = item.repo || ""
    root.formYunxiaoMcpToken = item.yunxiaoMcpToken || ""
    root.formMimoTtsToken = item.mimoTtsToken || ""
    root.formYunxiaoProjectId = item.yunxiaoProjectId || ""
    root.editing = true
  }

  function payloadJson() {
    var name = String(root.formName || "").trim()
    var cwd = String(root.formCwd || "").trim()
    if (!name && cwd) {
      var parts = cwd.split("/")
      name = parts[parts.length - 1] || "project"
    }
    return JSON.stringify({
      name: name,
      cwd: cwd,
      repo: String(root.formRepo || "").trim(),
      yunxiaoMcpToken: String(root.formYunxiaoMcpToken || "").trim(),
      mimoTtsToken: String(root.formMimoTtsToken || "").trim(),
      yunxiaoProjectId: String(root.formYunxiaoProjectId || "").trim()
    })
  }

  function saveForm() {
    var json = payloadJson()
    var cmd = configCmd() + " "
    if (root.editIndex >= 0) cmd += "update " + root.editIndex + " " + shellQuote(json)
    else cmd += "add " + shellQuote(json)
    saveProc.command = ["bash", "-lc", cmd]
    saveProc.running = true
  }

  function deleteProject(index) {
    if (index < 0) return
    deleteProc.command = ["bash", "-lc", configCmd() + " delete " + index]
    deleteProc.running = true
    root.editing = false
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 4000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: statusProc
    command: ["bash", Quickshell.env("HOME") + "/.config/omarchy/plugins/kevin.maki-watch/status.sh", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(String(text || "{}"))
          root.workerInfo = data.worker || null
          root.countsInfo = data.counts || ({})
          root.items = data.projects || []
        } catch (e) {
          root.items = []
        }
      }
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.refresh() }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: { if (text && text.trim()) console.warn("maki-watch action:", text) }
    }
  }

  Process {
    id: envProc
    command: ["bash", "-lc", configCmd() + " env"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var env = JSON.parse(String(text || "{}"))
          if (env.yunxiaoMcpToken && !root.formYunxiaoMcpToken)
            root.formYunxiaoMcpToken = env.yunxiaoMcpToken
          if (env.mimoTtsToken && !root.formMimoTtsToken)
            root.formMimoTtsToken = env.mimoTtsToken
        } catch (e) {}
      }
    }
  }

  Process {
    id: pickDirProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var dir = String(text || "").trim()
        if (dir) {
          root.formCwd = dir
          if (!root.formName) {
            var parts = dir.split("/")
            root.formName = parts[parts.length - 1] || ""
          }
        }
      }
    }
  }

  Process { id: openProc }
  Process {
    id: launchProc
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: { if (text && text.trim()) console.warn("maki-watch launch:", text) }
    }
  }
  Process {
    id: saveProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { root.editing = false; root.refresh() } }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: { if (text && text.trim()) console.warn("maki-watch save:", text) }
    }
  }
  Process {
    id: deleteProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.refresh() }
    stderr: StdioCollector { waitForEnd: true }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barGlyph()
    tooltipText: "HC-Agents / Maki · " + root.summaryText()
    onPressed: { root.refresh(); root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    contentWidth: panel.fittedContentWidth(Commons.Style.space(480))
    contentHeight: panel.fittedContentHeight(contentCol.implicitHeight, Commons.Style.space(620))

    PanelKeyCatcher {
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: contentCol
          width: parent.width
          spacing: Commons.Style.space(8)

          RowLayout {
            width: parent.width
            Text {
              Layout.fillWidth: true
              text: root.editing ? (root.editIndex >= 0 ? "Edit project" : "Add project") : "HC-Agents · Maki"
              color: root.barForeground
              font.family: bar ? bar.fontFamily : Commons.Style.font.family
              font.pixelSize: Commons.Style.font.title
              font.bold: true
            }
            Button {
              visible: !root.editing && !!root.workerInfo
              text: "Portal"
              onClicked: root.openPortal()
            }
            Button {
              visible: !root.editing
              text: "+"
              onClicked: root.startAdd()
            }
          }

          Text {
            visible: !root.editing
            width: parent.width
            text: (root.workerInfo ? ("Worker: " + root.workerInfo.worker_key + " (" + root.workerInfo.status + ") · ") : "") + root.summaryText()
            color: Qt.darker(root.barForeground, 1.35)
            font.family: bar ? bar.fontFamily : Commons.Style.font.family
            font.pixelSize: Commons.Style.font.caption
            elide: Text.ElideRight
          }

          Rectangle { width: parent.width; height: 1; color: Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.12) }

          Column {
            visible: !root.editing
            width: parent.width
            spacing: Commons.Style.space(6)

            Repeater {
              model: root.items
              delegate: Rectangle {
                required property var modelData
                width: contentCol.width
                radius: Commons.Style.cornerRadius
                color: rowMouse.containsMouse ? Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.10)
                                              : Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.04)
                implicitHeight: cardCol.implicitHeight + Commons.Style.space(14)

                MouseArea {
                  id: rowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton
                  onClicked: root.launchProject(modelData)
                }

                Column {
                  id: cardCol
                  anchors.left: parent.left; anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: Commons.Style.space(8)
                  spacing: Commons.Style.space(4)

                  RowLayout {
                    width: parent.width
                    spacing: Commons.Style.space(6)
                    Text { text: "●"; color: root.dotColor(modelData); font.pixelSize: Commons.Style.font.body }
                    Text {
                      Layout.fillWidth: true
                      text: clean(modelData.name)
                      color: root.barForeground
                      font.family: bar ? bar.fontFamily : Commons.Style.font.family
                      font.pixelSize: Commons.Style.font.body
                      font.bold: true
                      elide: Text.ElideRight
                    }
                    Text {
                      text: "[" + root.badgeText(modelData) + "]"
                      color: root.dotColor(modelData)
                      font.family: bar ? bar.fontFamily : Commons.Style.font.family
                      font.pixelSize: Commons.Style.font.caption
                      font.bold: true
                    }
                    Text {
                      text: clean(modelData.updatedAgo)
                      color: Qt.darker(root.barForeground, 1.45)
                      font.family: bar ? bar.fontFamily : Commons.Style.font.family
                      font.pixelSize: Commons.Style.font.caption
                    }
                  }

                  Text {
                    width: parent.width
                    text: (modelData.issueSerial ? ("#" + modelData.issueSerial + " · ") : "") + clean(modelData.title)
                    color: Qt.darker(root.barForeground, 1.25)
                    font.family: bar ? bar.fontFamily : Commons.Style.font.family
                    font.pixelSize: Commons.Style.font.caption
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    text: clean(modelData.cwd) + (modelData.modelName ? ("  ·  " + modelData.modelName) : "")
                    color: Qt.darker(root.barForeground, 1.65)
                    font.family: bar ? bar.fontFamily : Commons.Style.font.family
                    font.pixelSize: Commons.Style.font.caption
                    elide: Text.ElideMiddle
                  }

                  RowLayout {
                    width: parent.width
                    spacing: Commons.Style.space(6)
                    visible: modelData.managedBy === "hc-agents" && !!modelData.agentKey

                    Button {
                      text: "围观"
                      onClicked: root.runTrayAction(["watch", String(modelData.agentKey)], true)
                    }
                    Button {
                      visible: !modelData.manualLocked
                      text: "接管"
                      onClicked: root.runTrayAction(["takeover", String(modelData.agentKey)], true)
                    }
                    Button {
                      visible: !!modelData.manualLocked
                      text: "交还"
                      onClicked: root.runTrayAction(["release", String(modelData.agentKey)], false)
                    }
                    Button {
                      visible: modelData.runState === "permission_pending" && modelData.activeRunId !== null && modelData.activeRunId !== undefined
                      text: "批准"
                      onClicked: root.runTrayAction(["intervene", String(modelData.activeRunId), "approve"], false)
                    }
                    Button {
                      visible: modelData.runState === "permission_pending" && modelData.activeRunId !== null && modelData.activeRunId !== undefined
                      text: "拒绝"
                      onClicked: root.runTrayAction(["intervene", String(modelData.activeRunId), "reject"], false)
                    }
                    Button {
                      visible: modelData.runState === "running" && modelData.activeRunId !== null && modelData.activeRunId !== undefined
                      text: "取消"
                      onClicked: root.runTrayAction(["intervene", String(modelData.activeRunId), "cancel"], false)
                    }
                    Item { Layout.fillWidth: true }
                    Button {
                      text: modelData.serviceActive ? "停用" : "启动"
                      onClicked: root.runTrayAction(["service", modelData.serviceActive ? "stop" : "start", String(modelData.agentKey)], false)
                    }
                  }

                  RowLayout {
                    width: parent.width
                    visible: modelData.managedBy !== "hc-agents" && modelData.configIndex >= 0
                    Item { Layout.fillWidth: true }
                    Button { text: "Edit"; onClicked: root.startEdit(modelData) }
                  }
                }
              }
            }

            Text {
              visible: (root.items || []).length === 0
              width: parent.width
              text: "No projects. Click + to add one."
              color: Qt.darker(root.barForeground, 1.4)
              font.family: bar ? bar.fontFamily : Commons.Style.font.family
              font.pixelSize: Commons.Style.font.body
              wrapMode: Text.Wrap
            }
          }

          Column {
            visible: root.editing
            width: parent.width
            spacing: Commons.Style.space(8)

            Text {
              width: parent.width
              text: "添加已有项目：选择现有目录即可直接启动（repo 可留空；若目录已是 git 仓库会自动跳过克隆）。"
              color: Qt.darker(root.barForeground, 1.35)
              font.family: bar ? bar.fontFamily : Commons.Style.font.family
              font.pixelSize: Commons.Style.font.caption
              wrapMode: Text.Wrap
            }

            Text { width: parent.width; text: "项目名称"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            TextField { width: parent.width; text: root.formName; placeholderText: "my-project (留空则取目录名)"; onTextChanged: root.formName = text }

            Text { width: parent.width; text: "项目目录"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            RowLayout {
              width: parent.width
              spacing: Commons.Style.space(6)
              TextField { Layout.fillWidth: true; text: root.formCwd; placeholderText: "~/projects/my-project"; onTextChanged: root.formCwd = text }
              Button { text: "选择目录"; onClicked: root.pickDirectory() }
            }

            Text { width: parent.width; text: "指向的 repo（已有项目可留空）"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            TextField { width: parent.width; text: root.formRepo; placeholderText: "git@github.com:org/repo.git"; onTextChanged: root.formRepo = text }

            Text { width: parent.width; text: "云效 MCP token"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            RowLayout {
              width: parent.width
              spacing: Commons.Style.space(6)
              TextField { Layout.fillWidth: true; text: root.formYunxiaoMcpToken; placeholderText: "YUNXIAO_MCP_TOKEN"; password: true; onTextChanged: root.formYunxiaoMcpToken = text }
              Button { text: "读环境变量"; onClicked: { root.formYunxiaoMcpToken = ""; root.loadTokensFromEnv() } }
            }

            Text { width: parent.width; text: "Mimo TTS token"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            RowLayout {
              width: parent.width
              spacing: Commons.Style.space(6)
              TextField { Layout.fillWidth: true; text: root.formMimoTtsToken; placeholderText: "MIMO_TTS_TOKEN"; password: true; onTextChanged: root.formMimoTtsToken = text }
              Button { text: "读环境变量"; onClicked: { root.formMimoTtsToken = ""; root.loadTokensFromEnv() } }
            }

            Text { width: parent.width; text: "云效项目 ID"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            TextField { width: parent.width; text: root.formYunxiaoProjectId; placeholderText: "project id"; onTextChanged: root.formYunxiaoProjectId = text }

            RowLayout {
              width: parent.width
              spacing: Commons.Style.space(8)
              Button { text: "Save"; onClicked: root.saveForm() }
              Button { text: "Cancel"; onClicked: root.editing = false }
              Item { Layout.fillWidth: true }
              Button { visible: root.editIndex >= 0; text: "Delete"; onClicked: root.deleteProject(root.editIndex) }
            }
          }
        }
      }
    }
  }
}
