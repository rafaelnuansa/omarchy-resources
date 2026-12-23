import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Procs.js" as Procs

BarWidget {
  id: root
  moduleName: "rafael.resources"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property int cpu: 0
  property int ram: 0
  property var last: null
  property real ramUsed: 0
  property real ramTotal: 0
  property var procs: []
  property bool popupOpen: false
  function close() { popupOpen = false }

  property string query: ""
  property string sortKey: "cpu"
  property int armedPid: 0
  property var fans: []
  property string cpuTemp: ""
  property var igpu: null
  property var dgpu: null
  readonly property var shown: Procs.view(procs, query, sortKey, 5)
  readonly property color fg: Commons.Color.popups.text
  property string tab: "proc"
  property string mode: ""
  // Laptop ASUS: profil daya sekaligus mengatur kurva kipas
  function setMode(name) {
    root.mode = name
    root.bar.run("omarchy-powerprofiles-set autodetect " + name)
  }
  property var info: []
  property var disks: []
  property var freqs: []
  property var threads: []
  property var lastThreads: []

  function readSensors(out) {
    var fanList = [], infoList = [], diskList = [], freqList = []
    out.trim().split("\n").forEach(function(line) {
      var f = line.split("|")
      if (f[0] === "i") infoList.push({ tab: f[1], label: f[2], value: f.slice(3).join("|") })
      else if (f[0] === "freq") freqList[Number(f[1])] = Number(f[2]) / 1000000
      else if (f[0] === "disk") diskList.push({ mount: f[1], used: Number(f[2]), size: Number(f[3]), fs: f[4], dev: f[5] })
      else if (f[0] === "mode") root.mode = f[1]
      else if (f[0] === "fan") fanList.push({ name: f[1], rpm: Number(f[2]) })
      else if (f[0] === "cputemp") root.cpuTemp = f[1] + "°C"
      else if (f[0] === "igpu") root.igpu = { mhz: Number(f[1]), max: Number(f[2]) }
      else if (f[0] === "dgpu") root.dgpu = f.length < 5 ? { off: true } : { off: false, load: Number(f[1]), temp: f[2], used: f[3], total: f[4] }
    })
    root.fans = fanList
    root.info = infoList
    root.disks = diskList
    root.freqs = freqList
  }

  // kill "PID:inode" memakai pidfd: ditolak kernel bila PID sudah dipakai proses lain
  function kill(proc) {
    if (root.armedPid !== proc.pid) { root.armedPid = proc.pid; disarm.restart(); return }
    root.armedPid = 0
    Quickshell.execDetached(["sh", "-c", '[ -n "$2" ] && env kill -- "$2" || omarchy-notification-send "Gagal menghentikan proses" "PID $1"', "sh", String(proc.pid), proc.id])
  }

  FileView {
    id: stat
    path: "/proc/stat"
    onLoaded: {
      var v = text().split("\n")[0].trim().split(/\s+/).slice(1, 9).map(Number)
      var total = v.reduce(function(a, b) { return a + b }, 0)
      var idle = v[3] + v[4]
      if (root.last && total > root.last.total)
        root.cpu = Math.round(100 * (1 - (idle - root.last.idle) / (total - root.last.total)))
      root.last = { total: total, idle: idle }

      var now = text().split("\n").filter(function(l) { return /^cpu\d/.test(l) }).map(function(l) {
        var n = l.trim().split(/\s+/).slice(1, 9).map(Number)
        return { total: n.reduce(function(a, b) { return a + b }, 0), idle: n[3] + n[4] }
      })
      root.threads = now.map(function(t, i) {
        var prev = root.lastThreads[i]
        return prev && t.total > prev.total ? Math.round(100 * (1 - (t.idle - prev.idle) / (t.total - prev.total))) : 0
      })
      root.lastThreads = now
    }
  }
  FileView {
    id: mem
    path: "/proc/meminfo"
    onLoaded: {
      var t = text()
      var total = Number(/MemTotal:\s+(\d+)/.exec(t)[1])
      var avail = Number(/MemAvailable:\s+(\d+)/.exec(t)[1])
      root.ram = Math.round(100 * (total - avail) / total)
      root.ramTotal = total / 1048576
      root.ramUsed = (total - avail) / 1048576
    }
  }
  // Proses & sensor hanya dibaca saat dropdown terbuka
  Process {
    id: top
    // identitas dibaca sebelum top, jadi tidak mungkin milik proses yang lebih baru dari yang tampil.
    // getino berhenti bila sebuah PID keburu mati, maka diulang
    command: ["sh", "-c", "cd /proc && for i in 1 2 3; do getino -p [0-9]* 2>/dev/null && break; done; LC_ALL=C exec top -bn2 -d1 -w512"]
    // daftar dibekukan selama menunggu konfirmasi kill
    stdout: StdioCollector { onStreamFinished: if (!root.armedPid) root.procs = Procs.parse(text) }
  }
  Process {
    id: sensors
    command: ["bash", Qt.resolvedUrl("hw.sh").toString().replace("file://", "")]
    stdout: StdioCollector { onStreamFinished: root.readSensors(text) }
  }
  function refresh() { top.running = true; sensors.running = true }
  onPopupOpenChanged: {
    query = ""
    tab = "proc"
    armedPid = 0
    if (popupOpen) refresh()
  }
  Timer { id: disarm; interval: 3000; onTriggered: root.armedPid = 0 }
  Timer { interval: 2000; running: true; repeat: true; onTriggered: { stat.reload(); mem.reload(); if (root.popupOpen) root.refresh() } }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.fg
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: Style.font.body
  }

  component Pill: Rectangle {
    id: pill
    property string label
    property bool primary: false
    property color tint: Commons.Color.accent
    signal clicked()
    implicitWidth: caption.implicitWidth + Style.space(24)
    implicitHeight: Style.space(28)
    radius: Style.space(8)
    color: primary ? Qt.lighter(tint, hover.containsMouse ? 1.15 : 1) : Util.alpha(root.fg, hover.containsMouse ? 0.16 : 0.08)
    scale: hover.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
    Label {
      id: caption
      anchors.centerIn: parent
      text: pill.label
      font.weight: Font.Medium
      color: pill.primary ? "#ffffff" : root.fg
    }
    MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
  }

  component Meter: Column {
    id: meter
    property string label
    property string value
    property int percent
    spacing: Style.space(5)
    Item {
      width: parent.width
      height: name.height
      Label { id: name; text: meter.label; font.weight: Font.Medium }
      Label { anchors.right: parent.right; text: meter.value; opacity: 0.75 }
    }
    Rectangle {
      width: parent.width
      height: Style.space(6)
      radius: height / 2
      color: Util.alpha(root.fg, 0.12)
      Rectangle {
        width: parent.width * Math.min(100, meter.percent) / 100
        height: parent.height
        radius: height / 2
        color: meter.percent >= 85 ? Commons.Color.urgent : Commons.Color.accent
        Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      }
    }
  }

  component Card: Rectangle {
    id: card
    property string label
    property string value
    property string detail
    property int percent
    height: body.implicitHeight + Style.space(20)
    radius: Style.space(12)
    color: Util.alpha(root.fg, 0.06)
    Column {
      id: body
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(10)
      spacing: Style.space(4)
      Label { text: card.label; font.pixelSize: Style.font.bodySmall; opacity: 0.6 }
      Label { text: card.value; font.pixelSize: Style.font.display; font.weight: Font.Medium }
      Label { text: card.detail || " "; font.pixelSize: Style.font.bodySmall; opacity: 0.6; width: parent.width; elide: Text.ElideRight }
      Rectangle {
        width: parent.width
        height: Style.space(4)
        radius: height / 2
        color: Util.alpha(root.fg, 0.12)
        Rectangle {
          width: parent.width * Math.min(100, card.percent) / 100
          height: parent.height
          radius: height / 2
          color: card.percent >= 85 ? Commons.Color.urgent : Commons.Color.accent
          Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        }
      }
    }
  }

  component Info: Column {
    id: infoBox
    property string tabName
    spacing: Style.space(5)
    Repeater {
      model: root.info.filter(function(r) { return r.tab === infoBox.tabName })
      Item {
        id: infoRow
        required property var modelData
        width: infoBox.width
        height: detail.height
        Label { id: key; text: infoRow.modelData.label; opacity: 0.55 }
        Label {
          id: detail
          anchors.left: key.right
          anchors.leftMargin: Style.space(12)
          anchors.right: parent.right
          horizontalAlignment: Text.AlignRight
          wrapMode: Text.Wrap
          text: infoRow.modelData.value
        }
      }
    }
  }

  component Page: Flickable {
    default property alias rows: pageColumn.data
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentHeight: pageColumn.height
    Column { id: pageColumn; width: parent.width; spacing: Style.space(10) }
  }

  KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: search
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      Keys.onEscapePressed: root.close()
      width: parent.width
      spacing: Style.space(10)

      Item {
        width: parent.width
        height: Style.space(36)
        Rectangle {
          id: logo
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(36)
          height: width
          radius: Style.space(10)
          color: Util.alpha(Commons.Color.accent, 0.18)
          // Nerd Font: monitor dengan grafik
          Label { anchors.centerIn: parent; text: "\u{F0A07}"; color: Commons.Color.accent; font.pixelSize: Style.font.display }
        }
        Column {
          anchors.left: logo.right
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          Label { text: "Monitor Sistem"; font.pixelSize: Style.font.title; font.weight: Font.Medium }
          Label {
            readonly property var up: root.info.filter(function(r) { return r.label === "Uptime" })[0]
            text: up ? "Aktif " + up.value : "Memuat…"
            font.pixelSize: Style.font.bodySmall
            opacity: 0.55
          }
        }
      }

      Grid {
        id: cards
        width: parent.width
        columns: 2
        spacing: Style.space(8)
        readonly property real cardWidth: (width - spacing) / 2
        Card { width: cards.cardWidth; label: "CPU"; value: root.cpu + "%"; detail: root.cpuTemp; percent: root.cpu }
        Card { width: cards.cardWidth; label: "RAM"; value: root.ram + "%"; detail: root.ramUsed.toFixed(1) + " / " + root.ramTotal.toFixed(1) + " GiB"; percent: root.ram }
        Card {
          width: cards.cardWidth
          visible: !!root.igpu
          label: "iGPU Intel"
          value: root.igpu ? root.igpu.mhz + " MHz" : ""
          detail: root.igpu ? "maks " + root.igpu.max : ""
          percent: root.igpu ? Math.round(100 * root.igpu.mhz / root.igpu.max) : 0
        }
        Card {
          width: cards.cardWidth
          visible: !!root.dgpu
          label: "dGPU NVIDIA"
          value: !root.dgpu ? "" : root.dgpu.off ? "Tidur" : root.dgpu.load + "%"
          detail: root.dgpu && !root.dgpu.off ? root.dgpu.temp + "°C · " + root.dgpu.used + " MiB" : ""
          percent: root.dgpu && !root.dgpu.off ? root.dgpu.load : 0
        }
      }

      Repeater {
        model: root.fans
        Rectangle {
          id: fan
          required property var modelData
          // hijau tenang, kuning sedang, merah kencang
          readonly property color tone: modelData.rpm < 3500 ? "#30d158" : modelData.rpm < 5000 ? "#ffd60a" : "#ff453a"
          width: column.width
          height: Style.space(44)
          radius: Style.space(12)
          color: Util.alpha(tone, 0.12)
          Rectangle {
            id: badge
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(30)
            height: width
            radius: width / 2
            color: Util.alpha(fan.tone, 0.22)
            Label { anchors.centerIn: parent; text: "\u{F0210}"; color: fan.tone; font.pixelSize: Style.font.title }
          }
          Column {
            anchors.left: badge.right
            anchors.leftMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            Label { text: "Fan " + fan.modelData.name.replace(/_?fan$/, "").toUpperCase(); font.weight: Font.Medium }
            Label {
              text: fan.modelData.rpm === 0 ? "Berhenti" : fan.modelData.rpm < 3500 ? "Tenang" : fan.modelData.rpm < 5000 ? "Sedang" : "Kencang"
              color: fan.tone
              font.pixelSize: Style.font.bodySmall
            }
          }
          Label {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            text: fan.modelData.rpm + " RPM"
            color: fan.tone
            font.pixelSize: Style.font.title
            font.weight: Font.Medium
          }
        }
      }

      Row {
        id: modes
        width: parent.width
        spacing: Style.space(6)
        Repeater {
          // nama tetap dari daftar ini, jadi aman dirangkai ke perintah
          model: [["power-saver", "\u{F032A}  Senyap"], ["balanced", "\u{F05D1}  Seimbang"], ["performance", "\u{F0463}  Performa"]]
          Pill {
            required property var modelData
            width: (modes.width - modes.spacing * 2) / 3
            label: modelData[1]
            primary: root.mode === modelData[0]
            onClicked: root.setMode(modelData[0])
          }
        }
      }

      Row {
        spacing: Style.space(6)
        Repeater {
          model: [["proc", "Proses"], ["cpu", "CPU"], ["mem", "Memori"], ["gpu", "GPU"], ["disk", "Storage"]]
          Pill {
            required property var modelData
            label: modelData[1]
            primary: root.tab === modelData[0]
            onClicked: { root.tab = modelData[0]; (root.tab === "proc" ? search : column).forceActiveFocus() }
          }
        }
      }

      Item {
        width: parent.width
        height: Style.space(300)

        Column {
          anchors.fill: parent
          visible: root.tab === "proc"
          spacing: Style.space(8)
          TextField {
            id: search
            width: parent.width
            placeholderText: "Cari program atau PID…"
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            foreground: root.fg
            text: root.query
            onTextChanged: { root.query = text; root.armedPid = 0 }
            Keys.onEscapePressed: root.close()
          }

          Row {
            spacing: Style.space(6)
            Label { text: "Urutkan"; opacity: 0.55; anchors.verticalCenter: parent.verticalCenter }
            Pill { label: "CPU"; primary: root.sortKey === "cpu"; onClicked: root.sortKey = "cpu" }
            Pill { label: "RAM"; primary: root.sortKey === "mem"; onClicked: root.sortKey = "mem" }
          }

          Column {
            width: parent.width
            // tinggi tetap supaya panel tidak loncat saat mencari
            height: Style.space(32) * 5
            Label { visible: root.shown.length === 0; text: root.procs.length ? "Tidak ada yang cocok" : "Memuat…"; opacity: 0.55; topPadding: Style.space(8) }
            Repeater {
              model: root.shown
              Rectangle {
                id: line
                required property var modelData
                readonly property bool armed: root.armedPid === modelData.pid
                width: column.width
                height: Style.space(32)
                radius: Style.space(8)
                color: Util.alpha(armed ? Commons.Color.urgent : root.fg, armed ? 0.18 : rowHover.hovered ? 0.07 : 0)
                HoverHandler { id: rowHover }
                Item {
                  id: appIcon
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(20)
                  height: width
                  // cocokkan nama proses dengan perintah Exec / id / kelas di file .desktop
                readonly property var entry: {
                  var n = line.modelData.name.toLowerCase()
                  return DesktopEntries.applications.values.find(function(a) {
                    return String(a.id).toLowerCase() === n || String(a.startupClass).toLowerCase() === n
                      || (a.command.length > 0 && a.command[0].split("/").pop().toLowerCase().slice(0, 15) === n)
                  }) || DesktopEntries.heuristicLookup(n)
                }
                  readonly property string source: Quickshell.iconPath(entry && entry.icon ? entry.icon : line.modelData.name.toLowerCase(), true)
                  Image {
                    anchors.fill: parent
                    visible: appIcon.source !== ""
                    source: appIcon.source
                    sourceSize.width: width * 2
                    sourceSize.height: height * 2
                    asynchronous: true
                  }
                  Rectangle {
                    anchors.fill: parent
                    visible: appIcon.source === ""
                    radius: Style.space(5)
                    color: Util.alpha(root.fg, 0.12)
                    Label { anchors.centerIn: parent; text: line.modelData.name.charAt(0).toUpperCase(); font.pixelSize: Style.font.bodySmall; font.weight: Font.Medium }
                  }
                }
                Label {
                  anchors.left: appIcon.right
                  anchors.leftMargin: Style.space(10)
                  anchors.right: usage.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  text: line.modelData.name
                  elide: Text.ElideRight
                }
                Label {
                  id: usage
                  anchors.right: stop.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  opacity: 0.7
                  text: line.modelData.cpu.toFixed(0) + "% · " + (line.modelData.mem * root.ramTotal / 100).toFixed(1) + " GiB"
                }
                Pill {
                  id: stop
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(3)
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: Style.space(24)
                  implicitWidth: line.armed ? Style.space(52) : Style.space(26)
                  label: line.armed ? "Kill?" : "✕"
                  primary: line.armed
                  tint: Commons.Color.urgent
                  onClicked: root.kill(line.modelData)
                }
              }
            }
          }
        }

        Page {
          visible: root.tab === "cpu"
          Grid {
            id: grid
            width: parent.width
            columns: 2
            columnSpacing: Style.space(14)
            rowSpacing: Style.space(8)
            Repeater {
              // jumlah, bukan array, supaya bar tidak dibuat ulang tiap 2 detik
              model: root.threads.length
              Meter {
                required property int index
                width: (grid.width - grid.columnSpacing) / 2
                label: "T" + index
                value: (root.freqs[index] ? root.freqs[index].toFixed(1) + " GHz · " : "") + (root.threads[index] || 0) + "%"
                percent: root.threads[index] || 0
              }
            }
          }
          Info { width: parent.width; tabName: "cpu" }
        }

        Page {
          visible: root.tab === "mem"
          Info { width: parent.width; tabName: "mem" }
        }

        Page {
          visible: root.tab === "gpu"
          Info { width: parent.width; tabName: "gpu" }
        }

        Page {
          visible: root.tab === "disk"
          Repeater {
            model: root.disks
            Meter {
              required property var modelData
              width: parent.width
              label: modelData.mount + "  (" + modelData.fs + ")"
              value: (modelData.used / 1073741824).toFixed(1) + " / " + (modelData.size / 1073741824).toFixed(1) + " GiB"
              percent: Math.round(100 * modelData.used / modelData.size)
            }
          }
          Info { width: parent.width; tabName: "disk" }
        }
      }

      Pill {
        width: parent.width
        implicitHeight: Style.space(34)
        primary: true
        label: "Buka btop"
        onClicked: { root.close(); root.bar.run("omarchy-launch-or-focus-tui btop") }
      }
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // Nerd Font: chip (CPU) dan memori
    // Bar vertikal terlalu sempit untuk angka; angkanya ada di tooltip
    text: root.vertical ? "\u{F0EE0}" : "\u{F0EE0} " + root.cpu + "%   \u{F035B} " + root.ram + "%"
    tooltipText: "CPU " + root.cpu + "% · RAM " + root.ram + "%"
    onPressed: root.popupOpen = !root.popupOpen
  }
}
