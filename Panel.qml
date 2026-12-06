import QtQuick
import QtQuick.Controls
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Store.js" as Store
import "KeyMap.js" as KeyMap

Panel {
  id: root
  moduleName: "io.github.mortymerio.g604"
  ipcTarget: "io.github.mortymerio.g604"
  manageIpc: false

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color background: bar ? bar.background : Commons.Color.background
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property string helperPath: Qt.resolvedUrl("bin/g604-ctl").toString().replace(/^file:\/\//, "")

  // Synced hardware state (also settable via `omarchy agent look plugin --set`)
  property bool connected: false
  property string errorCode: ""
  property string errorDetail: ""
  property bool demoMode: false
  property bool busy: false
  property string deviceName: "Logitech G604"
  property bool isG604: true
  property int activeProfile: 0
  property var profiles: []
  property var battery: ({ present: false, online: false, model: "", percent: null, level: "Unknown", status: "Unknown" })
  property var presets: []
  property var savedMacros: []

  // UI navigation state
  property string activeTab: "dpi" // "dpi" | "buttons" | "macros" | "presets"
  property int editingButtonIndex: -1
  property string editActionType: "button"
  property string editValue: "1"
  property bool capturingKey: false
  property bool recordingMacro: false
  property var recordedSteps: []
  property double lastRecordTime: 0

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // ---- Computed helpers ------------------------------------------------------
  readonly property var currentProfile: {
    if (!Array.isArray(profiles) || profiles.length === 0) return null
    var idx = Math.max(0, Math.min(profiles.length - 1, activeProfile))
    return profiles[idx] || profiles[0]
  }

  readonly property int activeDpiValue: {
    var p = currentProfile
    if (!p || !Array.isArray(p.resolutions) || p.resolutions.length === 0) return 0
    for (var i = 0; i < p.resolutions.length; i++) {
      if (p.resolutions[i].active) return Number(p.resolutions[i].dpi || 0)
    }
    return Number(p.resolutions[0].dpi || 0)
  }

  readonly property bool batteryLow: {
    if (!battery || !battery.present) return false
    if (battery.percent !== null && battery.percent !== undefined) return Number(battery.percent) <= 15
    return battery.level === "Low" || battery.level === "Critical"
  }

  readonly property string batteryLabel: {
    if (!battery || !battery.present) return strings.t("battery.unknown")
    if (battery.percent !== null && battery.percent !== undefined) {
      return Commons.I18n.formatNumber(Number(battery.percent), 0) + "%"
    }
    var lvl = String(battery.level || "Unknown")
    var translated = strings.t("battery.level." + lvl)
    return translated.indexOf("battery.level.") === 0 ? lvl : translated
  }

  readonly property string batteryGlyph: {
    if (!battery || !battery.present) return "\u{F0091}" // md-battery_unknown
    if (battery.percent !== null && battery.percent !== undefined) {
      var p = Number(battery.percent)
      if (p >= 85) return "\u{F0079}" // md-battery
      if (p >= 55) return "\u{F0080}" // md-battery_70
      if (p >= 25) return "\u{F007D}" // md-battery_40
      return "\u{F007A}" // md-battery_10
    }
    switch (battery.level) {
    case "Full": return "\u{F0079}"
    case "High": return "\u{F0081}"
    case "Normal": return "\u{F007E}"
    case "Low": return "\u{F007B}"
    case "Critical": return "\u{F0083}"
    default: return "\u{F0091}"
    }
  }

  readonly property string barLabel: {
    var icon = "\u{F037D}" // md-mouse
    if (bar && bar.vertical) return icon
    if (connected && activeDpiValue > 0) {
      return icon + " " + Commons.I18n.formatNumber(activeDpiValue, 0)
    }
    if (battery && battery.present && battery.percent !== null && battery.percent !== undefined) {
      return icon + " " + Commons.I18n.formatNumber(Number(battery.percent), 0) + "%"
    }
    return icon
  }

  readonly property string barTooltip: {
    if (connected && currentProfile) {
      return Store.sanitizePlainText(
        strings.t("tooltip.connected")
          .arg(deviceName)
          .arg(currentProfile.name || ("P" + (activeProfile + 1)))
          .arg(Commons.I18n.formatNumber(activeDpiValue, 0))
          .arg(batteryLabel)
      )
    }
    if (errorCode === "ratbagd_unavailable") {
      return Store.sanitizePlainText(strings.t("tooltip.setup"))
    }
    return Store.sanitizePlainText(strings.t("tooltip.disconnected").arg(batteryLabel))
  }

  function syncFromStore(st) {
    root.connected = st.connected
    root.errorCode = st.error
    root.errorDetail = st.errorDetail
    root.demoMode = st.demoMode
    root.busy = st.busy
    root.deviceName = st.deviceName
    root.isG604 = st.isG604
    root.activeProfile = st.activeProfile
    root.profiles = st.profiles
    root.battery = st.battery
    root.presets = st.presets
    root.savedMacros = st.savedMacros
  }

  function execCli(args, isDemo) {
    ctlProc.outputBuffer = ""
    var full = [root.helperPath]
    if (isDemo) full.push("--mock")
    ctlProc.command = full.concat(args)
    ctlProc.running = true
  }

  function runCtl(args) {
    Store.enqueue(args, root)
  }

  function refresh() {
    runCtl(["status"])
  }

  function cycleProfile(delta) {
    if (!connected || !Array.isArray(profiles) || profiles.length === 0) return
    var enabledList = []
    for (var i = 0; i < profiles.length; i++) {
      if (profiles[i].enabled || profiles[i].index === activeProfile) enabledList.push(profiles[i].index)
    }
    if (enabledList.length <= 1) return
    var pos = enabledList.indexOf(activeProfile)
    var nextPos = (pos + delta + enabledList.length) % enabledList.length
    runCtl(["profile", "active", String(enabledList[nextPos])])
  }

  function cycleDpi() {
    var p = currentProfile
    if (!connected || !p || !Array.isArray(p.resolutions) || p.resolutions.length === 0) return
    var enabled = []
    var activeIdx = 0
    for (var i = 0; i < p.resolutions.length; i++) {
      if (!p.resolutions[i].disabled) enabled.push(p.resolutions[i].index)
      if (p.resolutions[i].active) activeIdx = p.resolutions[i].index
    }
    if (enabled.length <= 1) return
    var pos = enabled.indexOf(activeIdx)
    var nextIdx = enabled[(pos + 1) % enabled.length]
    runCtl(["dpi", "active", String(activeProfile), String(nextIdx)])
  }

  function startEditingButton(btn) {
    if (!btn) return
    root.editingButtonIndex = Number(btn.index)
    root.editActionType = String(btn.actionType || "none")
    root.capturingKey = false
    if (root.editActionType === "button") root.editValue = String(btn.button || 1)
    else if (root.editActionType === "special") root.editValue = String(btn.special || "resolution-up")
    else if (root.editActionType === "key") root.editValue = String(btn.key || "KEY_F13")
    else if (root.editActionType === "macro") {
      root.editValue = (savedMacros && savedMacros.length > 0) ? String(savedMacros[0].id) : ""
    } else {
      root.editValue = ""
    }
  }

  function applyButtonEdit() {
    if (editingButtonIndex < 0) return
    var pIdx = String(activeProfile)
    var bIdx = String(editingButtonIndex)
    if (editActionType === "none") {
      runCtl(["button", "set", pIdx, bIdx, "none"])
    } else if (editActionType === "macro") {
      var found = null
      for (var i = 0; i < savedMacros.length; i++) {
        if (savedMacros[i].id === editValue) { found = savedMacros[i]; break }
      }
      if (!found || !Array.isArray(found.steps) || found.steps.length === 0) return
      runCtl(["button", "set", pIdx, bIdx, "macro", JSON.stringify(found.steps)])
    } else {
      runCtl(["button", "set", pIdx, bIdx, editActionType, editValue])
    }
    editingButtonIndex = -1
    capturingKey = false
  }

  function handleRecordedKey(event, isPress) {
    var token = KeyMap.qtKeyToLinux(event.key)
    if (!token) return
    var now = Date.now()
    var next = recordedSteps.slice()
    if (lastRecordTime > 0 && next.length > 0 && next.length < 62) {
      var dt = Math.min(2000, Math.round(now - lastRecordTime))
      if (dt >= 15) next.push({ type: "wait", ms: dt })
    }
    if (next.length < 64) {
      next.push({ type: isPress ? "press" : "release", key: token })
    }
    lastRecordTime = now
    recordedSteps = next
  }

  // ---- Custom IPC ------------------------------------------------------------
  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
    function nextProfile(): void { root.cycleProfile(1) }
    function prevProfile(): void { root.cycleProfile(-1) }
    function nextDpi(): void { root.cycleDpi() }
  }

  // ---- Backend Process -------------------------------------------------------
  Process {
    id: ctlProc
    property string outputBuffer: ""
    stdout: SplitParser {
      onRead: function(line) {
        ctlProc.outputBuffer += line
      }
    }
    onExited: {
      Store.finishExec(ctlProc.outputBuffer)
    }
  }

  // Gentle periodic battery/status refresh (every 90s) only while leader is active
  Timer {
    id: batteryPoll
    interval: 90000
    repeat: true
    running: Store.isLeader(root) && (root.connected || (root.battery && root.battery.present))
    onTriggered: root.refresh()
  }

  onOpenedChanged: {
    if (opened) {
      editingButtonIndex = -1
      capturingKey = false
      recordingMacro = false
      refresh()
    } else {
      capturingKey = false
      recordingMacro = false
    }
  }

  Component.onCompleted: {
    Store.register(root)
    if (Store.isLeader(root)) refresh()
  }
  Component.onDestruction: Store.unregister(root)

  // ---- Bar Widget Button -----------------------------------------------------
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barLabel
    active: root.batteryLow
    tooltipText: root.barTooltip
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.cycleProfile(1)
      } else if (mouseButton === Qt.MiddleButton) {
        root.refresh()
      } else {
        root.toggle()
      }
    }
  }

  // ---- Inline Reusable Components --------------------------------------------
  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  component SectionHeader: PanelSectionHeader {
    foreground: root.foreground
    fontFamily: root.fontFamily
    bottomPadding: Style.space(2)
  }

  // ---- Panel -----------------------------------------------------------------
  readonly property int panelWidth: panel.fittedContentWidth(Style.space(420))

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: root.panelWidth
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(760))

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: mainColumn.implicitHeight
      anchors.fill: parent
      blocked: root.capturingKey || root.recordingMacro
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refresh()
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: panelFlick.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Column {
          id: mainColumn
          width: panelFlick.width
          spacing: Style.space(10)

          // ---- Hero Header ---------------------------------------------------
          Item {
            width: parent.width
            implicitHeight: Math.max(heroInfo.implicitHeight, heroActions.implicitHeight)

            Column {
              id: heroInfo
              anchors.left: parent.left
              anchors.right: heroActions.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              Row {
                spacing: Style.space(6)
                PlainText {
                  text: "\u{F037D}"
                  color: root.accent
                  font.pixelSize: Style.font.subtitle
                }
                PlainText {
                  text: root.deviceName
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }
                PlainText {
                  visible: root.demoMode
                  text: "[" + strings.t("header.demo") + "]"
                  color: root.accent
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              PlainText {
                width: parent.width
                color: root.dim
                font.pixelSize: Style.font.bodySmall
                text: root.connected && root.currentProfile
                  ? strings.t("header.subtitle")
                      .arg(root.currentProfile.name || ("Profile " + (root.activeProfile + 1)))
                      .arg(Commons.I18n.formatNumber(root.activeDpiValue, 0))
                      .arg(Commons.I18n.formatNumber(Number(root.currentProfile.reportRate || 1000), 0))
                  : (root.battery && root.battery.present ? root.battery.model : strings.t("disconnected.title"))
              }
            }

            Row {
              id: heroActions
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              // Battery pill
              Rectangle {
                visible: root.battery && root.battery.present
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
                color: Style.selectedFillFor(root.foreground, root.batteryLow ? root.urgent : root.accent)
                implicitWidth: battRow.implicitWidth + Style.space(12)
                implicitHeight: Style.space(26)
                anchors.verticalCenter: parent.verticalCenter

                Row {
                  id: battRow
                  anchors.centerIn: parent
                  spacing: Style.space(4)
                  PlainText {
                    text: root.batteryGlyph
                    color: root.batteryLow ? root.urgent : root.foreground
                    font.pixelSize: Style.font.bodySmall
                  }
                  PlainText {
                    text: root.batteryLabel
                    color: root.batteryLow ? root.urgent : root.foreground
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }
                }
              }

              Button {
                iconText: "\u{F0450}" // md-refresh
                tooltipText: Store.sanitizePlainText(strings.t("header.refresh"))
                foreground: root.foreground
                accent: root.accent
                bordered: true
                horizontalPadding: Style.space(8)
                verticalPadding: Style.space(4)
                iconSpinning: root.busy
                onClicked: root.refresh()
              }
            }
          }

          PanelSeparator {
            width: parent.width
            color: root.foreground
          }

          // ---- Setup / Disconnected State ------------------------------------
          Column {
            visible: !root.connected
            width: parent.width
            spacing: Style.space(8)

            PlainText {
              width: parent.width
              font.bold: true
              text: root.errorCode === "ratbagd_unavailable"
                ? strings.t("setup.title")
                : strings.t("disconnected.title")
            }

            PlainText {
              width: parent.width
              wrapMode: Text.WordWrap
              color: root.dim
              font.pixelSize: Style.font.bodySmall
              text: root.errorCode === "ratbagd_unavailable"
                ? strings.t("setup.body")
                : strings.t("disconnected.body")
            }

            Rectangle {
              visible: root.errorCode === "ratbagd_unavailable"
              width: parent.width
              implicitHeight: cmdText.implicitHeight + Style.space(12)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
              color: Style.selectedFillFor(root.foreground, root.accent)

              PlainText {
                id: cmdText
                anchors.fill: parent
                anchors.margins: Style.space(6)
                wrapMode: Text.WrapAnywhere
                font.pixelSize: Style.font.bodySmall
                text: strings.t("setup.command")
              }
            }

            Row {
              spacing: Style.space(8)
              Button {
                text: strings.t("setup.retry")
                foreground: root.foreground
                accent: root.accent
                bordered: true
                onClicked: root.refresh()
              }
              Button {
                text: strings.t("setup.tryDemo")
                foreground: root.foreground
                accent: root.accent
                selected: true
                bordered: true
                onClicked: Store.setDemoMode(true, root)
              }
            }
          }

          // ---- Main Connected Body -------------------------------------------
          Column {
            visible: root.connected && root.currentProfile !== null
            width: parent.width
            spacing: Style.space(10)

            // Demo banner
            Row {
              visible: root.demoMode
              width: parent.width
              spacing: Style.space(8)
              Button {
                text: strings.t("setup.exitDemo")
                foreground: root.foreground
                accent: root.accent
                bordered: true
                onClicked: Store.setDemoMode(false, root)
              }
            }

            // Navigation tabs
            ButtonGroup {
              width: parent.width
              foreground: root.foreground
              background: root.background
              accent: root.accent
              fontFamily: root.fontFamily
              value: root.activeTab
              options: [
                { value: "dpi", label: strings.t("tabs.dpi") },
                { value: "buttons", label: strings.t("tabs.buttons") },
                { value: "macros", label: strings.t("tabs.macros") },
                { value: "presets", label: strings.t("tabs.presets") }
              ]
              onChanged: function(v) {
                root.activeTab = v
                root.editingButtonIndex = -1
                root.capturingKey = false
                root.recordingMacro = false
              }
            }

            // =================================================================
            // TAB 1: DPI & PROFILES
            // =================================================================
            Column {
              visible: root.activeTab === "dpi"
              width: parent.width
              spacing: Style.space(10)

              SectionHeader {
                width: parent.width
                text: strings.t("section.profiles")
              }

              Row {
                width: parent.width
                spacing: Style.space(6)
                Repeater {
                  model: root.profiles
                  Button {
                    required property var modelData
                    text: String(modelData.index + 1) + (modelData.enabled ? "" : "·")
                    tooltipText: Store.sanitizePlainText(modelData.name || ("Profile " + (modelData.index + 1)))
                    selected: modelData.index === root.activeProfile
                    bordered: true
                    foreground: root.foreground
                    accent: root.accent
                    horizontalPadding: Style.space(10)
                    onClicked: root.runCtl(["profile", "active", String(modelData.index)])
                  }
                }
              }

              // Active profile name & enable toggle
              Row {
                width: parent.width
                spacing: Style.space(6)

                TextField {
                  id: profileNameField
                  width: parent.width - saveNameBtn.implicitWidth - profileToggle.implicitWidth - Style.space(12)
                  foreground: root.foreground
                  accent: root.accent
                  placeholderText: strings.t("profile.renamePlaceholder")
                  text: root.currentProfile ? String(root.currentProfile.name || "") : ""
                  onAccepted: {
                    if (text.trim().length > 0) {
                      root.runCtl(["profile", "name", String(root.activeProfile), text.trim()])
                    }
                  }
                }

                Button {
                  id: saveNameBtn
                  text: strings.t("profile.save")
                  foreground: root.foreground
                  accent: root.accent
                  bordered: true
                  anchors.verticalCenter: parent.verticalCenter
                  onClicked: {
                    if (profileNameField.text.trim().length > 0) {
                      root.runCtl(["profile", "name", String(root.activeProfile), profileNameField.text.trim()])
                    }
                  }
                }

                ToggleSwitch {
                  id: profileToggle
                  anchors.verticalCenter: parent.verticalCenter
                  foreground: root.foreground
                  accent: root.accent
                  checked: root.currentProfile ? Boolean(root.currentProfile.enabled) : true
                  onToggled: {
                    var next = !(root.currentProfile && root.currentProfile.enabled)
                    root.runCtl(["profile", "enable", String(root.activeProfile), next ? "on" : "off"])
                  }
                }
              }

              // Polling Rate
              SectionHeader {
                width: parent.width
                text: strings.t("section.pollingRate")
              }

              ButtonGroup {
                width: parent.width
                foreground: root.foreground
                background: root.background
                accent: root.accent
                fontFamily: root.fontFamily
                value: root.currentProfile ? String(root.currentProfile.reportRate) : "1000"
                options: {
                  var rates = (root.currentProfile && Array.isArray(root.currentProfile.reportRates))
                    ? root.currentProfile.reportRates
                    : [125, 250, 500, 1000]
                  return rates.map(function(r) {
                    return { value: String(r), label: String(r) + " Hz" }
                  })
                }
                onChanged: function(hz) {
                  root.runCtl(["rate", "set", String(root.activeProfile), String(hz)])
                }
              }

              // DPI Stages
              SectionHeader {
                width: parent.width
                text: strings.t("section.dpiStages")
              }

              Repeater {
                model: root.currentProfile ? root.currentProfile.resolutions : []
                Column {
                  required property var modelData
                  width: parent.width
                  spacing: Style.space(2)
                  opacity: modelData.disabled ? 0.45 : 1.0

                  Item {
                    width: parent.width
                    implicitHeight: Math.max(stageLeft.implicitHeight, stageRight.implicitHeight)

                    Row {
                      id: stageLeft
                      anchors.left: parent.left
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(6)

                      Button {
                        text: strings.t("dpi.stage").arg(String(modelData.index + 1))
                        selected: Boolean(modelData.active)
                        bordered: true
                        foreground: root.foreground
                        accent: root.accent
                        horizontalPadding: Style.space(8)
                        verticalPadding: Style.space(2)
                        fontSize: Style.font.bodySmall
                        onClicked: root.runCtl(["dpi", "active", String(root.activeProfile), String(modelData.index)])
                      }

                      PlainText {
                        visible: Boolean(modelData.active)
                        text: strings.t("dpi.active")
                        color: root.accent
                        font.pixelSize: Style.font.bodySmall
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                      }
                    }

                    Row {
                      id: stageRight
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(8)

                      PlainText {
                        text: Commons.I18n.formatNumber(Math.round(dpiSlider.liveValue), 0) + " DPI"
                        font.pixelSize: Style.font.bodySmall
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                      }

                      ToggleSwitch {
                        anchors.verticalCenter: parent.verticalCenter
                        foreground: root.foreground
                        accent: root.accent
                        checked: !Boolean(modelData.disabled)
                        onToggled: {
                          var nextDisabled = !Boolean(modelData.disabled)
                          root.runCtl(["dpi", "disable", String(root.activeProfile), String(modelData.index), nextDisabled ? "on" : "off"])
                        }
                      }
                    }
                  }

                  PanelSlider {
                    id: dpiSlider
                    width: parent.width
                    bar: root.bar
                    minimum: Number(modelData.minDpi || 100)
                    maximum: Number(modelData.maxDpi || 25500)
                    step: Number(modelData.step || 50)
                    integer: true
                    value: Number(modelData.dpi || 800)
                    onReleased: function(v) {
                      var snapped = Math.round(v / step) * step
                      root.runCtl(["dpi", "set", String(root.activeProfile), String(modelData.index), String(snapped)])
                    }
                  }
                }
              }
            }

            // =================================================================
            // TAB 2: BUTTONS (15-button G604 mapper)
            // =================================================================
            Column {
              visible: root.activeTab === "buttons"
              width: parent.width
              spacing: Style.space(8)

              // Interactive G604 Side-View Thumb Grid Diagram (G4-G9)
              Rectangle {
                visible: root.isG604
                width: parent.width
                implicitHeight: diagramCol.implicitHeight + Style.space(14)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : 0
                color: Style.selectedFillFor(root.foreground, root.accent)

                Column {
                  id: diagramCol
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.margins: Style.space(7)
                  spacing: Style.space(6)

                  // Orientation header: Front (Wheel) <--- ---> Back (Palm)
                  Item {
                    width: parent.width
                    implicitHeight: Math.max(frontLbl.implicitHeight, backLbl.implicitHeight)

                    PlainText {
                      id: frontLbl
                      anchors.left: parent.left
                      text: strings.t("diagram.front")
                      color: root.dim
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                    PlainText {
                      id: backLbl
                      anchors.right: parent.right
                      text: strings.t("diagram.back")
                      color: root.dim
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                  }

                  // Side-view silhouette + 2x3 clickable G4-G9 buttons
                  Item {
                    id: mouseSilhouette
                    width: parent.width
                    height: Style.space(124)

                    Canvas {
                      id: mouseCanvas
                      anchors.fill: parent
                      onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var w = width
                        var h = height

                        // Subtle mouse side-profile silhouette (nose on left, palm arch on right)
                        ctx.beginPath()
                        ctx.moveTo(w * 0.04, h * 0.84)
                        ctx.quadraticCurveTo(w * 0.03, h * 0.56, w * 0.14, h * 0.36)
                        ctx.bezierCurveTo(w * 0.28, h * 0.12, w * 0.56, h * 0.06, w * 0.78, h * 0.18)
                        ctx.bezierCurveTo(w * 0.94, h * 0.28, w * 0.97, h * 0.58, w * 0.95, h * 0.84)
                        ctx.quadraticCurveTo(w * 0.94, h * 0.92, w * 0.84, h * 0.92)
                        ctx.lineTo(w * 0.10, h * 0.92)
                        ctx.quadraticCurveTo(w * 0.04, h * 0.92, w * 0.04, h * 0.84)
                        ctx.closePath()
                        ctx.fillStyle = Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.07)
                        ctx.fill()
                        ctx.lineWidth = 1.5
                        ctx.strokeStyle = Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.30)
                        ctx.stroke()

                        // Scroll wheel bump on top-left (front)
                        ctx.beginPath()
                        ctx.roundedRect(w * 0.14, h * 0.17, w * 0.10, h * 0.13, 6, 6)
                        ctx.fillStyle = Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
                        ctx.fill()
                        ctx.strokeStyle = Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.65)
                        ctx.stroke()
                      }
                      Connections {
                        target: root
                        function onForegroundChanged() { mouseCanvas.requestPaint() }
                        function onAccentChanged() { mouseCanvas.requestPaint() }
                      }
                    }

                    // 2x3 physical thumb grid (Front-to-Back = Left-to-Right):
                    // Top row:    G7 (idx 6) · G8 (idx 7) · G9 (idx 8)
                    // Bottom row: G4 (idx 3) · G6 (idx 5) · G5 (idx 4)
                    Grid {
                      anchors.horizontalCenter: parent.horizontalCenter
                      anchors.verticalCenter: parent.verticalCenter
                      anchors.verticalCenterOffset: Style.space(6)
                      columns: 3
                      rowSpacing: Style.space(5)
                      columnSpacing: Style.space(5)

                      Repeater {
                        model: [
                          { idx: 6, tag: "G7" },
                          { idx: 7, tag: "G8" },
                          { idx: 8, tag: "G9" },
                          { idx: 3, tag: "G4" },
                          { idx: 5, tag: "G6" },
                          { idx: 4, tag: "G5" }
                        ]

                        Rectangle {
                          id: thumbTile
                          required property var modelData
                          readonly property var btnObj: {
                            var list = (root.currentProfile && Array.isArray(root.currentProfile.buttons))
                              ? root.currentProfile.buttons : []
                            return modelData.idx < list.length ? list[modelData.idx] : null
                          }
                          readonly property bool isSelected: root.editingButtonIndex === modelData.idx

                          width: Math.floor((mouseSilhouette.width * 0.72 - Style.space(10)) / 3)
                          height: Style.space(36)
                          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(5)) : 0
                          color: isSelected
                            ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.28)
                            : (tileMouse.containsMouse
                                ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.18)
                                : Qt.rgba(root.background.r, root.background.g, root.background.b, 0.65))
                          border.width: isSelected ? 1.5 : 1
                          border.color: isSelected
                            ? root.accent
                            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35)

                          Column {
                            anchors.centerIn: parent
                            width: parent.width - Style.space(6)
                            spacing: Style.space(1)

                            PlainText {
                              width: parent.width
                              horizontalAlignment: Text.AlignHCenter
                              font.bold: true
                              font.pixelSize: Style.font.bodySmall
                              color: thumbTile.isSelected ? root.accent : root.foreground
                              text: thumbTile.modelData.tag
                            }

                            PlainText {
                              width: parent.width
                              horizontalAlignment: Text.AlignHCenter
                              font.pixelSize: Math.max(9, Style.font.caption - 1)
                              color: root.dim
                              text: KeyMap.formatButtonBinding(thumbTile.btnObj)
                            }
                          }

                          MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (thumbTile.btnObj) root.startEditingButton(thumbTile.btnObj)
                          }
                        }
                      }
                    }
                  }

                  PlainText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    color: root.dim
                    font.pixelSize: Style.font.caption
                    text: strings.t("diagram.hint")
                  }
                }
              }

              // Inline Button Editor Card
              Rectangle {
                visible: root.editingButtonIndex >= 0
                width: parent.width
                implicitHeight: editorCol.implicitHeight + Style.space(16)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : 0
                color: Style.selectedFillFor(root.foreground, root.accent)

                Column {
                  id: editorCol
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.margins: Style.space(8)
                  spacing: Style.space(8)

                  Item {
                    width: parent.width
                    implicitHeight: Math.max(editTitle.implicitHeight, closeEditBtn.implicitHeight)

                    PlainText {
                      id: editTitle
                      anchors.left: parent.left
                      anchors.right: closeEditBtn.left
                      anchors.verticalCenter: parent.verticalCenter
                      font.bold: true
                      text: {
                        var btns = root.currentProfile ? root.currentProfile.buttons : []
                        var b = (root.editingButtonIndex >= 0 && root.editingButtonIndex < btns.length)
                          ? btns[root.editingButtonIndex]
                          : null
                        return strings.t("button.editing").arg(b ? b.label : "")
                      }
                    }

                    Button {
                      id: closeEditBtn
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      text: strings.t("button.close")
                      foreground: root.foreground
                      accent: root.accent
                      bordered: true
                      verticalPadding: Style.space(2)
                      onClicked: {
                        root.editingButtonIndex = -1
                        root.capturingKey = false
                      }
                    }
                  }

                  ButtonGroup {
                    width: parent.width
                    foreground: root.foreground
                    background: root.background
                    accent: root.accent
                    fontFamily: root.fontFamily
                    fontSize: Style.font.bodySmall
                    value: root.editActionType
                    options: [
                      { value: "button", label: strings.t("button.type.button") },
                      { value: "key", label: strings.t("button.type.key") },
                      { value: "special", label: strings.t("button.type.special") },
                      { value: "macro", label: strings.t("button.type.macro") },
                      { value: "none", label: strings.t("button.type.none") }
                    ]
                    onChanged: function(v) {
                      root.editActionType = v
                      root.capturingKey = false
                      if (v === "button") root.editValue = "1"
                      else if (v === "key") root.editValue = "KEY_F13"
                      else if (v === "special") root.editValue = "resolution-up"
                      else if (v === "macro") root.editValue = (root.savedMacros.length > 0 ? String(root.savedMacros[0].id) : "")
                      else root.editValue = ""
                    }
                  }

                  // Mouse button picker
                  Dropdown {
                    visible: root.editActionType === "button"
                    width: parent.width
                    showLabel: false
                    foreground: root.foreground
                    background: root.background
                    accent: root.accent
                    fontFamily: root.fontFamily
                    options: KeyMap.MOUSE_BUTTON_OPTIONS
                    value: root.editValue
                    onChanged: function(v) { root.editValue = v }
                  }

                  // Special action picker
                  Dropdown {
                    visible: root.editActionType === "special"
                    width: parent.width
                    showLabel: false
                    foreground: root.foreground
                    background: root.background
                    accent: root.accent
                    fontFamily: root.fontFamily
                    options: KeyMap.SPECIAL_OPTIONS
                    value: root.editValue
                    onChanged: function(v) { root.editValue = v }
                  }

                  // Keyboard key capture + quick dropdown
                  Column {
                    visible: root.editActionType === "key"
                    width: parent.width
                    spacing: Style.space(6)

                    Row {
                      width: parent.width
                      spacing: Style.space(6)

                      Button {
                        id: keyCaptureBtn
                        text: root.capturingKey
                          ? strings.t("button.captureKey")
                          : (strings.t("button.captureStart") + ": " + KeyMap.shortKeyName(root.editValue))
                        selected: root.capturingKey
                        bordered: true
                        foreground: root.foreground
                        accent: root.accent
                        onClicked: {
                          root.capturingKey = !root.capturingKey
                          if (root.capturingKey) keyCaptureSink.forceActiveFocus()
                        }
                      }

                      Item {
                        id: keyCaptureSink
                        width: 1
                        height: 1
                        focus: root.capturingKey
                        Keys.onPressed: function(event) {
                          if (!root.capturingKey) return
                          var tok = KeyMap.qtKeyToLinux(event.key)
                          if (tok) {
                            root.editValue = tok
                            root.capturingKey = false
                          }
                          event.accepted = true
                        }
                      }
                    }

                    Dropdown {
                      width: parent.width
                      showLabel: false
                      foreground: root.foreground
                      background: root.background
                      accent: root.accent
                      fontFamily: root.fontFamily
                      options: KeyMap.QUICK_KEY_OPTIONS
                      value: root.editValue
                      onChanged: function(v) { root.editValue = v }
                    }
                  }

                  // Saved Macro picker
                  Dropdown {
                    visible: root.editActionType === "macro"
                    width: parent.width
                    showLabel: false
                    foreground: root.foreground
                    background: root.background
                    accent: root.accent
                    fontFamily: root.fontFamily
                    options: root.savedMacros.map(function(m) {
                      return { value: String(m.id), label: String(m.name) }
                    })
                    value: root.editValue
                    onChanged: function(v) { root.editValue = v }
                  }

                  Button {
                    text: strings.t("button.apply")
                    selected: true
                    bordered: true
                    foreground: root.foreground
                    accent: root.accent
                    onClicked: root.applyButtonEdit()
                  }
                }
              }

              // Grouped button rows
              Repeater {
                model: [
                  { group: "thumb", title: strings.t("section.thumbButtons") },
                  { group: "top", title: strings.t("section.topButtons") },
                  { group: "wheel", title: strings.t("section.wheelButtons") },
                  { group: "primary", title: strings.t("section.primaryButtons") },
                  { group: "extra", title: strings.t("section.extraButtons") }
                ]

                Column {
                  required property var modelData
                  readonly property var groupButtons: {
                    var all = (root.currentProfile && Array.isArray(root.currentProfile.buttons))
                      ? root.currentProfile.buttons : []
                    var g = modelData.group
                    return all.filter(function(b) { return b.group === g })
                  }
                  visible: groupButtons.length > 0
                  width: parent.width
                  spacing: Style.space(4)

                  SectionHeader {
                    width: parent.width
                    text: modelData.title
                  }

                  Repeater {
                    model: groupButtons
                    Button {
                      required property var modelData
                      width: parent.width
                      leftAlign: true
                      bordered: true
                      selected: root.editingButtonIndex === Number(modelData.index)
                      foreground: root.foreground
                      accent: root.accent
                      text: modelData.label + "  →  " + KeyMap.formatButtonBinding(modelData)
                      onClicked: root.startEditingButton(modelData)
                    }
                  }
                }
              }
            }

            // =================================================================
            // TAB 3: MACROS (Recorder + Library)
            // =================================================================
            Column {
              visible: root.activeTab === "macros"
              width: parent.width
              spacing: Style.space(8)

              SectionHeader {
                width: parent.width
                text: strings.t("section.macroRecorder")
              }

              TextField {
                id: macroNameField
                width: parent.width
                foreground: root.foreground
                accent: root.accent
                placeholderText: strings.t("macro.namePlaceholder")
              }

              Row {
                width: parent.width
                spacing: Style.space(6)

                Button {
                  text: root.recordingMacro ? strings.t("macro.stop") : strings.t("macro.record")
                  selected: root.recordingMacro
                  bordered: true
                  foreground: root.recordingMacro ? root.urgent : root.foreground
                  accent: root.recordingMacro ? root.urgent : root.accent
                  onClicked: {
                    root.recordingMacro = !root.recordingMacro
                    if (root.recordingMacro) {
                      root.lastRecordTime = 0
                      macroCaptureSink.forceActiveFocus()
                    }
                  }
                }

                Button {
                  text: strings.t("macro.addWait")
                  bordered: true
                  foreground: root.foreground
                  accent: root.accent
                  onClicked: {
                    var next = root.recordedSteps.slice()
                    if (next.length < 64) {
                      next.push({ type: "wait", ms: 50 })
                      root.recordedSteps = next
                    }
                  }
                }

                Button {
                  text: strings.t("macro.clear")
                  bordered: true
                  foreground: root.foreground
                  accent: root.accent
                  onClicked: {
                    root.recordedSteps = []
                    root.lastRecordTime = 0
                  }
                }
              }

              // Hidden focus sink for recording hardware macro keystrokes
              Item {
                id: macroCaptureSink
                width: 1
                height: 1
                focus: root.recordingMacro
                Keys.onPressed: function(event) {
                  if (!root.recordingMacro || event.isAutoRepeat) return
                  root.handleRecordedKey(event, true)
                  event.accepted = true
                }
                Keys.onReleased: function(event) {
                  if (!root.recordingMacro || event.isAutoRepeat) return
                  root.handleRecordedKey(event, false)
                  event.accepted = true
                }
              }

              Rectangle {
                width: parent.width
                implicitHeight: macroPreviewText.implicitHeight + Style.space(14)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
                color: Style.selectedFillFor(root.foreground, root.recordingMacro ? root.urgent : root.accent)

                PlainText {
                  id: macroPreviewText
                  anchors.fill: parent
                  anchors.margins: Style.space(7)
                  wrapMode: Text.WordWrap
                  font.pixelSize: Style.font.bodySmall
                  color: root.recordedSteps.length > 0 ? root.foreground : root.dim
                  text: root.recordedSteps.length > 0
                    ? KeyMap.formatMacroPreview(root.recordedSteps)
                    : (root.recordingMacro ? strings.t("macro.recordingHint") : strings.t("macro.empty"))
                }
              }

              Button {
                text: strings.t("macro.save")
                selected: true
                bordered: true
                foreground: root.foreground
                accent: root.accent
                enabled: root.recordedSteps.length > 0 && macroNameField.text.trim().length > 0
                opacity: enabled ? 1.0 : 0.45
                onClicked: {
                  root.recordingMacro = false
                  root.runCtl(["macro", "save", macroNameField.text.trim(), JSON.stringify(root.recordedSteps)])
                  macroNameField.text = ""
                  root.recordedSteps = []
                  root.lastRecordTime = 0
                }
              }

              PanelSeparator {
                width: parent.width
                color: root.foreground
              }

              SectionHeader {
                width: parent.width
                text: strings.t("section.savedMacros")
              }

              Repeater {
                model: root.savedMacros
                Rectangle {
                  required property var modelData
                  width: parent.width
                  implicitHeight: macroRow.implicitHeight + Style.space(12)
                  radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
                  color: Style.selectedFillFor(root.foreground, root.accent)

                  Item {
                    id: macroRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Style.space(8)
                    implicitHeight: Math.max(macroInfoCol.implicitHeight, macroDelBtn.implicitHeight)

                    Column {
                      id: macroInfoCol
                      anchors.left: parent.left
                      anchors.right: macroDelBtn.left
                      anchors.rightMargin: Style.space(6)
                      spacing: Style.space(2)

                      PlainText {
                        width: parent.width
                        font.bold: true
                        text: String(modelData.name || modelData.id)
                      }
                      PlainText {
                        width: parent.width
                        color: root.dim
                        font.pixelSize: Style.font.bodySmall
                        text: strings.tn("macro.stepsCount", Array.isArray(modelData.steps) ? modelData.steps.length : 0)
                              .arg(Commons.I18n.formatNumber(Array.isArray(modelData.steps) ? modelData.steps.length : 0, 0))
                              + " · " + KeyMap.formatMacroPreview(modelData.steps)
                      }
                    }

                    Button {
                      id: macroDelBtn
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      text: strings.t("macro.delete")
                      bordered: true
                      foreground: root.foreground
                      accent: root.urgent
                      verticalPadding: Style.space(2)
                      onClicked: root.runCtl(["macro", "delete", String(modelData.id)])
                    }
                  }
                }
              }
            }

            // =================================================================
            // TAB 4: PRESETS (Local JSON backup/restore)
            // =================================================================
            Column {
              visible: root.activeTab === "presets"
              width: parent.width
              spacing: Style.space(8)

              SectionHeader {
                width: parent.width
                text: strings.t("section.savePreset")
              }

              Row {
                width: parent.width
                spacing: Style.space(6)

                TextField {
                  id: presetNameField
                  width: parent.width - savePresetBtn.implicitWidth - Style.space(6)
                  foreground: root.foreground
                  accent: root.accent
                  placeholderText: strings.t("preset.namePlaceholder")
                  onAccepted: {
                    if (text.trim().length > 0) {
                      root.runCtl(["preset", "save", text.trim(), String(root.activeProfile)])
                      text = ""
                    }
                  }
                }

                Button {
                  id: savePresetBtn
                  text: strings.t("preset.save")
                  selected: true
                  bordered: true
                  foreground: root.foreground
                  accent: root.accent
                  anchors.verticalCenter: parent.verticalCenter
                  onClicked: {
                    if (presetNameField.text.trim().length > 0) {
                      root.runCtl(["preset", "save", presetNameField.text.trim(), String(root.activeProfile)])
                      presetNameField.text = ""
                    }
                  }
                }
              }

              PanelSeparator {
                width: parent.width
                color: root.foreground
              }

              SectionHeader {
                width: parent.width
                text: strings.t("section.savedPresets")
              }

              PlainText {
                visible: root.presets.length === 0
                width: parent.width
                wrapMode: Text.WordWrap
                color: root.dim
                font.pixelSize: Style.font.bodySmall
                text: strings.t("preset.empty")
              }

              Repeater {
                model: root.presets
                Rectangle {
                  required property var modelData
                  width: parent.width
                  implicitHeight: presetRow.implicitHeight + Style.space(12)
                  radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
                  color: Style.selectedFillFor(root.foreground, root.accent)

                  Item {
                    id: presetRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Style.space(8)
                    implicitHeight: Math.max(presetInfoCol.implicitHeight, presetBtns.implicitHeight)

                    Column {
                      id: presetInfoCol
                      anchors.left: parent.left
                      anchors.right: presetBtns.left
                      anchors.rightMargin: Style.space(6)
                      spacing: Style.space(2)

                      PlainText {
                        width: parent.width
                        font.bold: true
                        text: String(modelData.name || modelData.id)
                      }
                      PlainText {
                        width: parent.width
                        color: root.dim
                        font.pixelSize: Style.font.bodySmall
                        text: strings.t("preset.meta")
                          .arg(Commons.I18n.formatNumber(Number(modelData.reportRate || 1000), 0))
                          .arg(Commons.I18n.formatNumber(Number(modelData.dpiCount || 5), 0))
                          .arg(Commons.I18n.formatNumber(Number(modelData.buttonCount || 15), 0))
                      }
                    }

                    Row {
                      id: presetBtns
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(4)

                      Button {
                        text: strings.t("preset.load")
                        selected: true
                        bordered: true
                        foreground: root.foreground
                        accent: root.accent
                        verticalPadding: Style.space(2)
                        onClicked: root.runCtl(["preset", "load", String(modelData.id), String(root.activeProfile)])
                      }
                      Button {
                        text: strings.t("preset.delete")
                        bordered: true
                        foreground: root.foreground
                        accent: root.urgent
                        verticalPadding: Style.space(2)
                        onClicked: root.runCtl(["preset", "delete", String(modelData.id)])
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
}
