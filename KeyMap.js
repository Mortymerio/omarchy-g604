.pragma library

// Qt key -> Linux KEY_* token translation and human-readable formatters for
// button mappings, special actions, and hardware macros.

var QT_KEY_TO_LINUX = {
  16777216: "KEY_ESC",
  16777217: "KEY_TAB",
  16777219: "KEY_BACKSPACE",
  16777220: "KEY_ENTER",
  16777221: "KEY_KPENTER",
  16777222: "KEY_INSERT",
  16777223: "KEY_DELETE",
  16777224: "KEY_PAUSE",
  16777232: "KEY_HOME",
  16777233: "KEY_END",
  16777234: "KEY_LEFT",
  16777235: "KEY_UP",
  16777236: "KEY_RIGHT",
  16777237: "KEY_DOWN",
  16777238: "KEY_PAGEUP",
  16777239: "KEY_PAGEDOWN",
  16777248: "KEY_LEFTSHIFT",
  16777249: "KEY_LEFTCTRL",
  16777250: "KEY_LEFTMETA",
  16777251: "KEY_LEFTALT",
  16777252: "KEY_CAPSLOCK",
  16777264: "KEY_F1",
  16777265: "KEY_F2",
  16777266: "KEY_F3",
  16777267: "KEY_F4",
  16777268: "KEY_F5",
  16777269: "KEY_F6",
  16777270: "KEY_F7",
  16777271: "KEY_F8",
  16777272: "KEY_F9",
  16777273: "KEY_F10",
  16777274: "KEY_F11",
  16777275: "KEY_F12",
  16777276: "KEY_F13",
  16777277: "KEY_F14",
  16777278: "KEY_F15",
  16777279: "KEY_F16",
  16777280: "KEY_F17",
  16777281: "KEY_F18",
  16777282: "KEY_F19",
  16777283: "KEY_F20",
  16777284: "KEY_F21",
  16777285: "KEY_F22",
  16777286: "KEY_F23",
  16777287: "KEY_F24",
  32: "KEY_SPACE",
  45: "KEY_MINUS",
  61: "KEY_EQUAL",
  91: "KEY_LEFTBRACE",
  93: "KEY_RIGHTBRACE",
  59: "KEY_SEMICOLON",
  39: "KEY_APOSTROPHE",
  96: "KEY_GRAVE",
  92: "KEY_BACKSLASH",
  44: "KEY_COMMA",
  46: "KEY_DOT",
  47: "KEY_SLASH"
}

function qtKeyToLinux(qtKey) {
  var k = Number(qtKey)
  if (QT_KEY_TO_LINUX[k]) return QT_KEY_TO_LINUX[k]
  // Digits 0-9 (48..57)
  if (k >= 48 && k <= 57) return "KEY_" + String.fromCharCode(k)
  // Letters A-Z (65..90)
  if (k >= 65 && k <= 90) return "KEY_" + String.fromCharCode(k)
  return ""
}

function shortKeyName(linuxKey) {
  var s = String(linuxKey || "").replace(/^KEY_/, "")
  var pretty = {
    LEFTCTRL: "Ctrl",
    RIGHTCTRL: "RCtrl",
    LEFTSHIFT: "Shift",
    RIGHTSHIFT: "RShift",
    LEFTALT: "Alt",
    RIGHTALT: "AltGr",
    LEFTMETA: "Super",
    RIGHTMETA: "RSuper",
    BACKSPACE: "Bksp",
    SPACE: "Space",
    ENTER: "Enter",
    ESC: "Esc",
    DELETE: "Del",
    PAGEUP: "PgUp",
    PAGEDOWN: "PgDn",
    PLAYPAUSE: "Play/Pause",
    VOLUMEUP: "Vol+",
    VOLUMEDOWN: "Vol-",
    MUTE: "Mute",
    NEXTSONG: "Next",
    PREVIOUSSONG: "Prev"
  }
  return pretty[s] || s
}

var MOUSE_BUTTON_OPTIONS = [
  { value: "1", label: "Left Click (1)" },
  { value: "2", label: "Right Click (2)" },
  { value: "3", label: "Middle Click (3)" },
  { value: "4", label: "Back (4)" },
  { value: "5", label: "Forward (5)" },
  { value: "6", label: "Button 6" },
  { value: "7", label: "Button 7" },
  { value: "8", label: "Button 8" }
]

var SPECIAL_OPTIONS = [
  { value: "resolution-alternate", label: "DPI Shift" },
  { value: "resolution-up", label: "DPI Up" },
  { value: "resolution-down", label: "DPI Down" },
  { value: "resolution-cycle-up", label: "DPI Cycle Up" },
  { value: "resolution-cycle-down", label: "DPI Cycle Down" },
  { value: "resolution-default", label: "DPI Default" },
  { value: "profile-cycle-up", label: "Profile Cycle Up" },
  { value: "profile-cycle-down", label: "Profile Cycle Down" },
  { value: "wheel-left", label: "Wheel Tilt Left" },
  { value: "wheel-right", label: "Wheel Tilt Right" },
  { value: "doubleclick", label: "Double Click" },
  { value: "battery-level", label: "Battery Level LED" }
]

var QUICK_KEY_OPTIONS = [
  { value: "KEY_LEFTCTRL", label: "Ctrl" },
  { value: "KEY_LEFTSHIFT", label: "Shift" },
  { value: "KEY_LEFTALT", label: "Alt" },
  { value: "KEY_LEFTMETA", label: "Super" },
  { value: "KEY_SPACE", label: "Space" },
  { value: "KEY_ENTER", label: "Enter" },
  { value: "KEY_ESC", label: "Esc" },
  { value: "KEY_TAB", label: "Tab" },
  { value: "KEY_PLAYPAUSE", label: "Media Play/Pause" },
  { value: "KEY_NEXTSONG", label: "Media Next" },
  { value: "KEY_PREVIOUSSONG", label: "Media Prev" },
  { value: "KEY_MUTE", label: "Volume Mute" },
  { value: "KEY_VOLUMEUP", label: "Volume Up" },
  { value: "KEY_VOLUMEDOWN", label: "Volume Down" },
  { value: "KEY_F13", label: "F13 (Hyprland bind)" },
  { value: "KEY_F14", label: "F14 (Hyprland bind)" },
  { value: "KEY_F15", label: "F15 (Hyprland bind)" },
  { value: "KEY_F16", label: "F16 (Hyprland bind)" },
  { value: "KEY_F17", label: "F17 (Hyprland bind)" },
  { value: "KEY_F18", label: "F18 (Hyprland bind)" }
]

function formatSpecial(code) {
  for (var i = 0; i < SPECIAL_OPTIONS.length; i++) {
    if (SPECIAL_OPTIONS[i].value === code) return SPECIAL_OPTIONS[i].label
  }
  return String(code || "")
}

function formatMouseButton(num) {
  var s = String(num)
  for (var i = 0; i < MOUSE_BUTTON_OPTIONS.length; i++) {
    if (MOUSE_BUTTON_OPTIONS[i].value === s) return MOUSE_BUTTON_OPTIONS[i].label
  }
  return "Button " + s
}

function formatMacroPreview(steps) {
  if (!steps || !steps.length) return "—"
  var parts = []
  for (var i = 0; i < steps.length; i++) {
    var st = steps[i]
    if (st.type === "press") parts.push("↓" + shortKeyName(st.key))
    else if (st.type === "release") parts.push("↑" + shortKeyName(st.key))
    else if (st.type === "wait") parts.push(st.ms + "ms")
  }
  var joined = parts.join(" ")
  return joined.length > 44 ? joined.slice(0, 41) + "..." : joined
}

function formatButtonBinding(btn) {
  if (!btn) return "—"
  switch (btn.actionType) {
  case "none": return "Disabled"
  case "button": return formatMouseButton(btn.button)
  case "special": return formatSpecial(btn.special)
  case "key": return shortKeyName(btn.key)
  case "macro": return "Macro: " + formatMacroPreview(btn.macro)
  default: return "—"
  }
}
