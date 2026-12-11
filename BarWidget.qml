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

  function clean(value) {
    var s = String(value === null || value === undefined ? "" : value)
    s = s.replace(/[<>&"'\n\r\t]/g, " ").replace(/\s+/g, " ").trim().slice(0, 60)
    return s === "" ? "--" : s
  }

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function shellQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'"
  }

  function openWindow(windowName) {
    openProc.command = ["bash", "-lc",
      "tmux has-session -t maki 2>/dev/null && tmux select-window -t " + shellQuote("maki:" + windowName) + " 2>/dev/null; " +
      "omarchy-launch-or-focus-tui --app-id=org.omarchy.maki -- tmux attach-session -t maki"]
    openProc.running = true
    root.close()
  }

  function summaryText() {
    if (!items || items.length === 0) return "No maki projects"
    var running = 0
    for (var i = 0; i < items.length; i++) if (items[i].running) running++
    return running + "/" + items.length + " running"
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
            name: clean(parts[0]),
            window: parts[1],
            cwd: parts[2],
            running: parts[3] === "1",
            title: clean(parts[4]),
            updatedAgo: clean(parts[5])
          })
        }
        root.items = next
      }
    }
  }

  Process { id: openProc }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰆍" // terminal icon (maki in tmux)
    tooltipText: "Maki workspaces · " + root.summaryText()
    onPressed: {
      root.refresh()
      root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    contentWidth: panel.fittedContentWidth(Commons.Style.space(340))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Commons.Style.space(420))

    PanelKeyCatcher {
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        Column {
          id: column
          width: flick.width
          spacing: Commons.Style.space(6)

          Text {
            width: parent.width
            text: "Maki agents"
            color: root.barForeground
            font.family: bar ? bar.fontFamily : Commons.Style.font.family
            font.pixelSize: Commons.Style.font.title
            font.bold: true
          }

          Text {
            width: parent.width
            text: root.summaryText()
            color: Qt.darker(root.barForeground, 1.35)
            font.family: bar ? bar.fontFamily : Commons.Style.font.family
            font.pixelSize: Commons.Style.font.caption
          }

          Rectangle {
            width: parent.width
            height: 1
            color: Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.12)
          }

          Repeater {
            model: root.items
            delegate: Rectangle {
              required property var modelData
              width: column.width
              radius: Commons.Style.cornerRadius
              color: mouse.containsMouse ? Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.10)
                                         : Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.04)
              implicitHeight: rowContent.implicitHeight + Commons.Style.space(12)

              MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.openWindow(modelData.window)
              }

              Column {
                id: rowContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Commons.Style.space(8)
                spacing: Commons.Style.space(2)

                RowLayout {
                  width: parent.width
                  spacing: Commons.Style.space(6)

                  Text {
                    text: modelData.running ? "●" : "○"
                    color: modelData.running ? "#7bd88f" : Qt.darker(root.barForeground, 1.7)
                    font.pixelSize: Commons.Style.font.body
                  }
                  Text {
                    Layout.fillWidth: true
                    text: modelData.name
                    color: root.barForeground
                    font.family: bar ? bar.fontFamily : Commons.Style.font.family
                    font.pixelSize: Commons.Style.font.body
                    font.bold: true
                    elide: Text.ElideRight
                  }
                  Text {
                    text: modelData.updatedAgo
                    color: Qt.darker(root.barForeground, 1.4)
                    font.family: bar ? bar.fontFamily : Commons.Style.font.family
                    font.pixelSize: Commons.Style.font.caption
                  }
                }

                Text {
                  width: parent.width
                  text: modelData.title
                  color: Qt.darker(root.barForeground, 1.25)
                  font.family: bar ? bar.fontFamily : Commons.Style.font.family
                  font.pixelSize: Commons.Style.font.caption
                  elide: Text.ElideRight
                }

                Text {
                  width: parent.width
                  text: modelData.cwd
                  color: Qt.darker(root.barForeground, 1.6)
                  font.family: bar ? bar.fontFamily : Commons.Style.font.family
                  font.pixelSize: Commons.Style.font.caption
                  elide: Text.ElideMiddle
                }
              }
            }
          }

          Text {
            visible: !root.items || root.items.length === 0
            width: parent.width
            text: "No maki tmux windows found."
            color: Qt.darker(root.barForeground, 1.4)
            font.family: bar ? bar.fontFamily : Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
          }
        }
      }
    }
  }
}
