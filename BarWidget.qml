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
  property var configProjects: []
  property bool editing: false
  property int editIndex: -1
  property string formName: ""
  property string formCwd: ""
  property string formRepo: ""
  property string formYunxiaoMcpToken: ""
  property string formMimoTtsToken: ""
  property string formYunxiaoProjectId: ""

  readonly property string pluginDir: Quickshell.env("HOME") + "/.config/omarchy/plugins/kevin.maki-watch"
  readonly property string configPath: Quickshell.env("HOME") + "/.config/omarchy/maki-watch.json"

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
    if (!configProc.running) configProc.running = true
  }

  function summaryText() {
    var list = root.displayItems()
    if (!list || list.length === 0) return "No maki projects"
    var running = 0
    for (var i = 0; i < list.length; i++) if (list[i].running) running++
    return running + "/" + list.length + " running"
  }

  function displayItems() {
    var out = []
    var statusByCwd = ({})
    for (var i = 0; i < items.length; i++) {
      statusByCwd[items[i].cwd] = items[i]
    }
    var cfg = configProjects || []
    if (cfg.length > 0) {
      for (var j = 0; j < cfg.length; j++) {
        var p = cfg[j] || ({})
        var cwd = String(p.cwd || "")
        var st = statusByCwd[cwd] || ({})
        out.push({
          name: clean(p.name || st.name || (cwd ? cwd.split("/").pop() : "project")),
          window: String(p.window || p.name || st.window || (cwd ? cwd.split("/").pop() : "")),
          cwd: cwd,
          running: !!st.running,
          title: clean(st.title || p.repo || "(no session)"),
          updatedAgo: clean(st.updatedAgo || "--"),
          repo: String(p.repo || ""),
          yunxiaoMcpToken: String(p.yunxiaoMcpToken || ""),
          mimoTtsToken: String(p.mimoTtsToken || ""),
          yunxiaoProjectId: String(p.yunxiaoProjectId || ""),
          configIndex: j
        })
      }
      return out
    }
    for (var k = 0; k < items.length; k++) {
      var it = items[k]
      out.push({
        name: it.name, window: it.window, cwd: it.cwd, running: it.running,
        title: it.title, updatedAgo: it.updatedAgo,
        repo: "", yunxiaoMcpToken: "", mimoTtsToken: "", yunxiaoProjectId: "", configIndex: -1
      })
    }
    return out
  }

  function launchProject(item) {
    if (item.configIndex >= 0) {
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
    if (!startDir) startDir = Quickshell.env("HOME") + "/"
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
    var obj = {
      name: name,
      cwd: cwd,
      repo: String(root.formRepo || "").trim(),
      yunxiaoMcpToken: String(root.formYunxiaoMcpToken || "").trim(),
      mimoTtsToken: String(root.formMimoTtsToken || "").trim(),
      yunxiaoProjectId: String(root.formYunxiaoProjectId || "").trim()
    }
    return JSON.stringify(obj)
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

  function openConfigFile() {
    openConfigProc.command = ["bash", "-lc",
      "cfg=" + shellQuote(configPath) + "; mkdir -p \"$HOME/.config/omarchy\"; " +
      "[ -f \"$cfg\" ] || printf '{\\n  \\\"projects\\\": []\\n}\\n' > \"$cfg\"; " +
      "if command -v omarchy-editor >/dev/null 2>&1; then omarchy-editor \"$cfg\"; " +
      "elif command -v xdg-open >/dev/null 2>&1; then xdg-open \"$cfg\"; else ${EDITOR:-nano} \"$cfg\"; fi"]
    openConfigProc.running = true
    root.close()
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 5000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: statusProc
    command: ["bash", Quickshell.env("HOME") + "/.config/omarchy/plugins/kevin.maki-watch/status.sh"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").trim().split("\n")
        var next = []
        for (var i = 0; i < lines.length; i++) {
          var line = lines[i]
          if (!line) continue
          var parts = line.split("\t")
          if (parts.length < 6) continue
          next.push({
            name: clean(parts[0]), window: parts[1], cwd: parts[2],
            running: parts[3] === "1", title: clean(parts[4]), updatedAgo: clean(parts[5])
          })
        }
        root.items = next
      }
    }
  }

  Process {
    id: configProc
    command: ["bash", "-lc", configCmd() + " list 2>/dev/null || echo '{\"projects\":[]}'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(String(text || "{\"projects\":[]}"))
          root.configProjects = data.projects || []
        } catch (e) {
          root.configProjects = []
        }
      }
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
  Process { id: openConfigProc }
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
    text: "󰆍"
    tooltipText: "Maki workspaces · " + root.summaryText()
    onPressed: { root.refresh(); root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    contentWidth: panel.fittedContentWidth(Commons.Style.space(440))
    contentHeight: panel.fittedContentHeight(contentCol.implicitHeight, Commons.Style.space(560))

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
              text: root.editing ? (root.editIndex >= 0 ? "Edit project" : "Add project") : "Maki agents"
              color: root.barForeground
              font.family: bar ? bar.fontFamily : Commons.Style.font.family
              font.pixelSize: Commons.Style.font.title
              font.bold: true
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
            text: root.summaryText()
            color: Qt.darker(root.barForeground, 1.35)
            font.family: bar ? bar.fontFamily : Commons.Style.font.family
            font.pixelSize: Commons.Style.font.caption
          }

          Rectangle { width: parent.width; height: 1; color: Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.12) }

          Column {
            visible: !root.editing
            width: parent.width
            spacing: Commons.Style.space(6)

            Repeater {
              model: root.displayItems()
              delegate: Rectangle {
                required property var modelData
                width: contentCol.width
                radius: Commons.Style.cornerRadius
                color: rowMouse.containsMouse ? Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.10)
                                              : Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.04)
                implicitHeight: rowBody.implicitHeight + Commons.Style.space(12)

                MouseArea {
                  id: rowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton
                  onClicked: root.launchProject(modelData)
                }

                RowLayout {
                  id: rowBody
                  anchors.left: parent.left; anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: Commons.Style.space(8)
                  spacing: Commons.Style.space(8)

                  Column {
                    Layout.fillWidth: true
                    spacing: Commons.Style.space(2)
                    RowLayout {
                      width: parent.width
                      spacing: Commons.Style.space(6)
                      Text { text: modelData.running ? "●" : "○"; color: modelData.running ? "#7bd88f" : Qt.darker(root.barForeground, 1.7); font.pixelSize: Commons.Style.font.body }
                      Text { Layout.fillWidth: true; text: modelData.name; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.body; font.bold: true; elide: Text.ElideRight }
                      Text { text: modelData.updatedAgo; color: Qt.darker(root.barForeground, 1.4); font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
                    }
                    Text { width: parent.width; text: modelData.title; color: Qt.darker(root.barForeground, 1.25); font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; elide: Text.ElideRight }
                    Text { width: parent.width; text: modelData.cwd; color: Qt.darker(root.barForeground, 1.6); font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; elide: Text.ElideMiddle }
                  }

                  Button {
                    visible: modelData.configIndex >= 0
                    text: "Edit"
                    onClicked: root.startEdit(modelData)
                  }
                }
              }
            }

            Text {
              visible: root.displayItems().length === 0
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
              TextField {
                Layout.fillWidth: true
                text: root.formCwd
                placeholderText: "~/projects/my-project"
                onTextChanged: root.formCwd = text
              }
              Button {
                text: "选择目录"
                onClicked: root.pickDirectory()
              }
            }

            Text { width: parent.width; text: "指向的 repo（已有项目可留空）"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            TextField { width: parent.width; text: root.formRepo; placeholderText: "git@github.com:org/repo.git"; onTextChanged: root.formRepo = text }

            Text { width: parent.width; text: "云效 MCP token"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            RowLayout {
              width: parent.width
              spacing: Commons.Style.space(6)
              TextField {
                Layout.fillWidth: true
                text: root.formYunxiaoMcpToken
                placeholderText: "YUNXIAO_MCP_TOKEN"
                password: true
                onTextChanged: root.formYunxiaoMcpToken = text
              }
              Button {
                text: "读环境变量"
                onClicked: { root.formYunxiaoMcpToken = ""; root.loadTokensFromEnv() }
              }
            }

            Text { width: parent.width; text: "Mimo TTS token"; color: root.barForeground; font.family: bar ? bar.fontFamily : Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption }
            RowLayout {
              width: parent.width
              spacing: Commons.Style.space(6)
              TextField {
                Layout.fillWidth: true
                text: root.formMimoTtsToken
                placeholderText: "MIMO_TTS_TOKEN"
                password: true
                onTextChanged: root.formMimoTtsToken = text
              }
              Button {
                text: "读环境变量"
                onClicked: { root.formMimoTtsToken = ""; root.loadTokensFromEnv() }
              }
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
