.pragma library

// Shared state and serialized command queue across every mounted G604 bar
// widget instance (multi-monitor safe). Rapid DPI drags coalesce by command
// slot so HID++ / ratbagd is never flooded.

var listeners = []
var leader = null
var pendingCmds = []
var running = false

var state = {
  connected: false,
  error: "",
  errorDetail: "",
  demoMode: false,
  busy: false,
  deviceName: "Logitech G604",
  deviceModel: "",
  isG604: true,
  activeProfile: 0,
  profiles: [],
  battery: {
    present: false,
    online: false,
    model: "",
    percent: null,
    level: "Unknown",
    status: "Unknown"
  },
  presets: [],
  savedMacros: []
}

// Neutralize any markup-shaped text before passing dynamic strings into shared
// Omarchy tooltip or notification sinks.
function sanitizePlainText(raw) {
  var s = String(raw === undefined || raw === null ? "" : raw)
  return s
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/[\r\n\t]+/g, " ")
    .trim()
}

function cmdKey(args) {
  if (!args || args.length === 0) return ""
  var head = String(args[0])
  if (head === "status") return "status"
  if (head === "dpi" && args.length >= 4 && args[1] === "set") {
    return "dpi:set:" + args[2] + ":" + args[3]
  }
  if (head === "rate" && args.length >= 3) {
    return "rate:" + args[2]
  }
  if (head === "profile" && args.length >= 2) {
    return "profile:" + args[1] + ":" + (args[2] || "")
  }
  return args.join(":")
}

function isLeader(panel) {
  return leader === panel
}

function register(panel) {
  if (listeners.indexOf(panel) < 0) listeners.push(panel)
  if (!leader) leader = panel
  panel.syncFromStore(state)
}

function unregister(panel) {
  listeners = listeners.filter(function(p) { return p !== panel })
  if (leader === panel) {
    var wasRunning = running
    running = false
    leader = listeners.length > 0 ? listeners[0] : null
    if (leader) {
      if (wasRunning) {
        enqueue(["status"], leader)
      } else if (pendingCmds.length > 0) {
        drainNext()
      }
    }
  }
}

function broadcast() {
  for (var i = 0; i < listeners.length; i++) {
    listeners[i].syncFromStore(state)
  }
}

function setDemoMode(enabled, runner) {
  state.demoMode = Boolean(enabled)
  pendingCmds = []
  broadcast()
  enqueue(["status"], runner)
}

function enqueue(args, runner) {
  if (!leader) leader = runner
  if (!leader) return
  if (running) {
    var slot = cmdKey(args)
    pendingCmds = pendingCmds.filter(function(c) { return cmdKey(c) !== slot })
    pendingCmds.push(args)
    return
  }
  running = true
  state.busy = true
  broadcast()
  leader.execCli(args, state.demoMode)
}

function drainNext() {
  if (!leader || running || pendingCmds.length === 0) {
    if (state.busy) {
      state.busy = false
      broadcast()
    }
    return
  }
  var next = pendingCmds.shift()
  running = true
  leader.execCli(next, state.demoMode)
}

function applySnapshot(raw) {
  var trimmed = String(raw || "").trim()
  if (!trimmed) return
  var data
  try {
    data = JSON.parse(trimmed)
  } catch (e) {
    state.error = "parse_error"
    state.errorDetail = String(e)
    broadcast()
    return
  }

  state.connected = Boolean(data.connected)
  state.error = data.error ? String(data.error) : ""
  state.errorDetail = data.errorDetail ? String(data.errorDetail) : ""

  if (data.battery && typeof data.battery === "object") {
    state.battery = {
      present: Boolean(data.battery.present),
      online: Boolean(data.battery.online),
      model: String(data.battery.model || ""),
      percent: (data.battery.percent === null || data.battery.percent === undefined) ? null : Number(data.battery.percent),
      level: String(data.battery.level || "Unknown"),
      status: String(data.battery.status || "Unknown")
    }
  }

  if (Array.isArray(data.presets)) state.presets = data.presets
  if (Array.isArray(data.savedMacros)) state.savedMacros = data.savedMacros

  if (state.connected) {
    var dev = data.device || {}
    state.deviceName = String(dev.name || "Logitech G604")
    state.deviceModel = String(dev.model || "")
    state.isG604 = Boolean(dev.isG604)
    state.activeProfile = Number(data.activeProfile || 0)
    state.profiles = Array.isArray(data.profiles) ? data.profiles : []
  }

  broadcast()
}

function finishExec(raw) {
  running = false
  applySnapshot(raw)
  drainNext()
}
