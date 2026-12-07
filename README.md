# Logitech G604 — Omarchy Shell Plugin

A native **Quickshell / QML** bar widget and configuration panel for **[Omarchy](https://omarchy.org)** that lets you configure your **Logitech G604 Lightspeed** (and other `libratbag`-compatible gaming mice) directly from the desktop bar — without needing Logitech G HUB or heavyweight external GUIs.

![Logitech G604 Omarchy Plugin Preview](preview.png)

---

## Table of Contents

- [Overview & Architecture](#overview--architecture)
- [Features](#features)
  - [Bar Widget](#bar-widget)
  - [DPI & Profiles Tab](#dpi--profiles-tab)
  - [Buttons Tab & Interactive G604 Diagram](#buttons-tab--interactive-g604-diagram)
  - [Hardware Macro Recorder & Library](#hardware-macro-recorder--library)
  - [Unlimited Local Presets](#unlimited-local-presets)
  - [Native HID++ Battery Telemetry](#native-hid-battery-telemetry)
  - [Polling Rate & Battery Life Guide](#polling-rate--battery-life-guide)
- [Requirements](#requirements)
- [Installation](#installation)
- [Hyprland IPC & Host-Level Macros](#hyprland-ipc--host-level-macros)
- [Backend CLI Reference (`bin/g604-ctl`)](#backend-cli-reference-bing604-ctl)
- [Configuration Files on Disk](#configuration-files-on-disk)
- [Troubleshooting](#troubleshooting)
- [Development & Testing](#development--testing)
- [Removal](#removal)
- [License](#license)

---

## Overview & Architecture

Unlike productivity mice (such as the MX Master series, which are controlled primarily via Solaar), the **Logitech G604 Lightspeed** is a gaming mouse with **onboard flash memory** storing up to **5 profiles**, **5 DPI stages per profile**, **16 programmable controls**, and **hardware-level keyboard macros**.

This plugin runs natively inside `omarchy-shell` with a clean three-layer architecture:

```text
┌──────────────────────────────────────────────────────────┐
│  1. Omarchy Shell UI (Quickshell / Qt 6 QML)             │
│     • Panel.qml  — Bar widget + KeyboardPanel (4 tabs)   │
│     • Store.js   — Multi-monitor shared state & queue    │
│     • KeyMap.js  — Qt <-> Linux keycode & label mapping  │
│     • i18n/      — Live English & Spanish translations   │
└──────────────────────────┬───────────────────────────────┘
                           │ Quickshell.Io.Process (JSON)
┌──────────────────────────▼───────────────────────────────┐
│  2. Python D-Bus Backend (bin/g604-ctl)                  │
│     • Talks to ratbagd over org.freedesktop.ratbag1      │
│     • Reads HID++ battery from /sys/class/power_supply/  │
│     • Manages local JSON presets, macros & profile names │
│     • Zero pip dependencies (uses system PyGObject/Gio)  │
└──────────────────────────┬───────────────────────────────┘
                           │ System D-Bus / sysfs
┌──────────────────────────▼───────────────────────────────┐
│  3. Linux System Services                                │
│     • ratbagd (libratbag systemd daemon, non-root user)  │
│     • Kernel hid-logitech-hidpp driver (battery status)  │
└──────────────────────────────────────────────────────────┘
```

### Design Highlights

- **Multi-monitor safe**: `Store.js` (`.pragma library`) coordinates all mounted bar instances through a single leader process and coalesces rapid DPI slider writes so HID++ / `ratbagd` is never flooded.
- **Fast atomic D-Bus reads & writes**: Uses `org.freedesktop.DBus.Properties.GetAll` for fast snapshots and commits changes atomically via `org.freedesktop.ratbag1.Device.Commit()`.
- **Omarchy UI safety & polish**: Every text element uses `Text.PlainText`, dynamic tooltip strings are sanitized against markup, animations respect `Style.duration(ms)`, and colors/fonts follow your live Omarchy theme automatically.
- **Zero-hardware Demo Mode**: If `ratbagd` is not installed yet, the panel shows the exact setup command and offers a built-in **Demo Mode** (`--mock`) so you can inspect and test every tab immediately.

---

## Features

### Bar Widget

- Displays a Nerd Font mouse icon (`󰍽`) and your **active DPI** (or battery percentage on horizontal bars; compact icon on vertical bars).
- Switches to the theme's **urgent color** when the battery drops to `Low`, `Critical`, or `≤ 15%`.
- Hover tooltip shows device name, active profile, active DPI, and battery state.
- **Mouse actions on the bar icon**:
  - **Left click**: Toggle the configuration panel.
  - **Right click**: Cycle through enabled onboard profiles.
  - **Middle click**: Refresh device and battery telemetry.

### DPI & Profiles Tab

- **Onboard Profiles (`1–5`)**: Switch the active onboard profile, toggle individual slots enabled/disabled, and assign custom display names *(stored locally in `~/.config/omarchy/g604/profile_names.json` when the mouse firmware does not support writable onboard names, and written to hardware when supported)*.
- **Polling Rate**: Switch between `125 Hz`, `250 Hz`, `500 Hz`, and `1000 Hz` per profile.
- **5 DPI Stages**:
  - Full sensor range support (`100–25,500 DPI` in `50 DPI` increments on HERO 25K firmware).
  - Click any stage badge to make it active immediately.
  - Toggle individual stages on/off so DPI cycling only visits the speeds you use.

### Buttons Tab & Interactive G604 Diagram

- **Interactive Left-Side G604 Diagram**: A vector-drawn side silhouette of the G604 (front scroll wheel on the left, palm on the right) displaying the exact physical 2×3 thumb cluster:
  - **Top row** (front → back): **`G7` · `G8` · `G9`**
  - **Bottom row** (front → back): **`G4` · `G6` · `G5`**
  - Each tile shows its live assigned binding and can be clicked directly to open the editor.
- **All 16 Controls Grouped Logically**:
  - **Thumb Grid (`G4–G9`)**
  - **Top & DPI Buttons** (`DPI Down`, `DPI Up`, extra controls)
  - **Scroll Wheel** (`Middle Click`, `Wheel Left`, `Wheel Right`)
  - **Primary Buttons** (`Left Click`, `Right Click`)
- **Supported Action Types**:
  - **Mouse**: `Left (1)`, `Right (2)`, `Middle (3)`, `Back (4)`, `Forward (5)`, `Button 6–8`.
  - **Key**: Live **Capture Key** button (press any key on your keyboard) or quick picker with modifiers, media keys (`Play/Pause`, `Next`, `Prev`, `Mute`, `Vol+/Vol-`), and **`F13–F24`** for custom Hyprland bindings.
  - **Special**: `DPI Shift`, `DPI Up/Down`, `DPI Cycle Up/Down`, `DPI Default`, `Profile Cycle Up/Down`, `Wheel Tilt Left/Right`, `Double Click`, `Battery Level LED`.
  - **Macro**: Assign any saved hardware macro from your library in one click.
  - **Disable (`none`)**: Turn off an unused button.

### Hardware Macro Recorder & Library

- **Interactive Recorder**: Click **Record**, type any key combination or sequence (e.g., `Ctrl+Shift+T`), and click **Stop**. Captures key press, key release, and real inter-key delays in milliseconds (plus a manual **`+50ms Wait`** button).
- **Onboard Flash Storage**: Assigned macros are written directly to the mouse's onboard memory via `ratbagd` (`KEY_PRESS` / `KEY_RELEASE` / `WAIT` tuples), so they work even across reboots or other operating systems.
- **Reusable Macro Library**: Ships with starter macros (`Copy`, `Paste`, `Undo`) and lets you save/delete your own custom macros in `~/.config/omarchy/g604/macros.json`.

### Unlimited Local Presets

- While the G604 stores 5 profiles in onboard flash, the **Presets** tab lets you save **unlimited** full profile snapshots (report rate + all 5 DPI stages + all 16 button bindings and macros) to `~/.config/omarchy/g604/presets/<name>.json`.
- Load any saved preset into the currently active onboard slot with one click — ideal for swapping between game-specific or app-specific layouts.

### Native HID++ Battery Telemetry

- Reads directly from `/sys/class/power_supply/hidpp_battery_*` provided by the Linux kernel's `hid-logitech-hidpp` driver (no Solaar daemon required).
- Automatically prioritizes the G604 / mouse battery when multiple Logitech devices (such as a wireless keyboard) are connected.
- Supports both numeric percentage (`capacity`) and discrete AA battery levels (`Full`, `High`, `Normal`, `Low`, `Critical`).

### Polling Rate & Battery Life Guide

Higher polling rates wake the Lightspeed radio more frequently and consume more AA battery power:

| Mode / Polling Rate | Latency | Battery Impact | Recommended Use |
|---|---|---|---|
| **125 Hz** (Lightspeed) | 8 ms | **Most eco (Lightspeed)** | Office, coding, browsing (up to 2–3× longer than 1000 Hz) |
| **250 Hz** (Lightspeed) | 4 ms | Low | Everyday desktop & productivity |
| **500 Hz** (Lightspeed) | 2 ms | Medium | General gaming & smooth desktop |
| **1000 Hz** (Lightspeed) | 1 ms | Highest (~240 h continuous) | Competitive FPS / fast gaming |
| **Bluetooth LE** (mouse switch) | ~8 ms | **Maximum eco (~5 months)** | Travel / light work *(read-only: `libratbag` cannot write profiles over BT)* |

> **Pro tip:** Set **Profile 1 (Desktop)** to `125 Hz` and **Profile 2 (Gaming)** to `1000 Hz`, then right-click the bar icon to switch between them instantly.

---

## Requirements

1. **Logitech G604** connected via its **Lightspeed USB receiver** (`046d:c539` / `046d:4085`) in **Onboard Memory Mode** *(or any other mouse supported by `libratbag`)*.
2. **`libratbag`** with the `ratbagd` systemd service running:
   ```bash
   sudo pacman -S libratbag
   sudo systemctl enable --now ratbagd
   ```
3. **Python 3** with `python-gobject` (pre-installed on Arch / Omarchy).

Verify that `libratbag` sees your mouse:
```bash
ratbagctl list
```

---

## Installation

### Via Omarchy CLI (Recommended)

```bash
omarchy plugin add https://github.com/Mortymerio/omarchy-g604.git --enable
```

### Manual / Local Install

```bash
git clone https://github.com/Mortymerio/omarchy-g604.git ~/.config/omarchy/plugins/io.github.mortymerio.g604
omarchy plugin validate ~/.config/omarchy/plugins/io.github.mortymerio.g604
omarchy plugin enable io.github.mortymerio.g604 right
```

---

## Hyprland IPC & Host-Level Macros

### Panel & Profile Hotkeys

The plugin registers the `io.github.mortymerio.g604` IPC target with `omarchy-shell`:

```conf
# ~/.config/hypr/bindings.conf
bindd = SUPER ALT, M, Toggle G604 Panel, exec, omarchy-shell io.github.mortymerio.g604 toggle
bindd = SUPER ALT, P, Next G604 Profile, exec, omarchy-shell io.github.mortymerio.g604 nextProfile
bindd = SUPER ALT, D, Next G604 DPI, exec, omarchy-shell io.github.mortymerio.g604 nextDpi
```

Available IPC methods: `open`, `close`, `show`, `hide`, `toggle`, `refresh`, `nextProfile`, `prevProfile`, `nextDpi`.

### Host-Level Macros (Launching Apps / Shell Scripts)

Onboard hardware macros only emit keyboard events. To trigger shell commands, window manager actions, or apps from a thumb button:

1. In the **Buttons** tab, map a thumb button (e.g., `G4–G9`) to **`F13`–`F24`** (available directly in the quick key picker).
2. Bind that key in `~/.config/hypr/bindings.conf`:
   ```conf
   bind = , F13, exec, omarchy-launch-browser
   bind = , F14, workspace, +1
   ```

---

## Backend CLI Reference (`bin/g604-ctl`)

The QML UI delegates all hardware operations to `bin/g604-ctl`, which always prints structured JSON and can also be scripted directly:

```bash
# Inspect full device state, profiles, DPIs, buttons, and battery
./bin/g604-ctl status | jq .

# Switch active profile (0..4), enable/disable, or rename
./bin/g604-ctl profile active 0
./bin/g604-ctl profile enable 1 on
./bin/g604-ctl profile name 0 "Desktop"

# Set polling rate (Hz) and DPI stages
./bin/g604-ctl rate set 0 125
./bin/g604-ctl dpi set 0 2 1600
./bin/g604-ctl dpi active 0 2
./bin/g604-ctl dpi disable 0 4 on

# Remap a button (types: none | button | special | key | macro)
./bin/g604-ctl button set 0 3 special resolution-alternate
./bin/g604-ctl button set 0 4 key KEY_F13
./bin/g604-ctl button set 0 6 macro '[{"type":"press","key":"KEY_LEFTCTRL"},{"type":"press","key":"KEY_C"},{"type":"wait","ms":20},{"type":"release","key":"KEY_C"},{"type":"release","key":"KEY_LEFTCTRL"}]'

# Save, load, or delete local profile presets
./bin/g604-ctl preset save "Valorant" 1
./bin/g604-ctl preset load valorant 0
./bin/g604-ctl preset delete valorant

# Run against a simulated G604 without hardware
./bin/g604-ctl --mock status | jq .
```

---

## Configuration Files on Disk

| Path | Purpose |
|---|---|
| `~/.config/omarchy/plugins/io.github.mortymerio.g604/` | Installed plugin directory |
| `~/.config/omarchy/g604/presets/*.json` | Saved local profile presets |
| `~/.config/omarchy/g604/macros.json` | Saved reusable macro library |
| `~/.config/omarchy/g604/profile_names.json` | Custom local display names for profiles 1–5 |

---

## Troubleshooting

- **`No supported mouse detected` after boot or wake (even though battery shows `Normal`)**:
  On boot or wake from sleep, `ratbagd` can start a few seconds before the wireless G604 finishes its HID++ handshake over the Lightspeed receiver. Because `/dev/hidraw*` already exists, `ratbagd` does not re-probe it until restarted.
  - **Quick fix**: Wake the mouse and run `sudo systemctl restart ratbagd`, then click **Retry**.
  - **Automatic fix (recommended)**: Install the bundled `udev` rule + `systemd` oneshot service so `ratbagd` automatically resyncs whenever the G604 comes online (only if `ratbagd` doesn't already see it):
    ```bash
    ~/.config/omarchy/plugins/io.github.mortymerio.g604/contrib/install-ratbagd-resync.sh
    ```
    *(Installs `contrib/systemd/ratbagd-g604-resync.service` and `contrib/udev/99-logitech-g604-ratbagd.rules` using `pkexec` or `sudo`.)*
- **`ratbagd service required` shown in the panel**:
  Install `libratbag` and enable the daemon (`sudo pacman -S libratbag && sudo systemctl enable --now ratbagd`), then click **Refresh**.
- **Mouse not detected over Bluetooth**:
  Connect the G604 using its **Lightspeed USB receiver** to configure onboard profiles. Once saved to onboard memory, the configured profiles will still work if you switch the mouse to Bluetooth later.
- **Changes not showing after editing QML files**:
  Run `omarchy-restart-shell` to clear Quickshell's QML component cache.
- **Mouse is asleep**:
  Move or click the G604 to wake it up, then click **Refresh** in the panel header.

---

## Development & Testing

```bash
# Run backend D-Bus/CLI & mock integration tests
python3 tests/test_backend.py

# Run Omarchy manifest, i18n parity, and QML UI safety tests
python3 tests/test_qml_safety.py

# Validate the Omarchy plugin manifest
omarchy plugin validate .

# Render a live bar widget screenshot and check for QML errors
omarchy agent look plugin . --set connected=true --set demoMode=true --out preview.png
```

---

## Removal

```bash
omarchy plugin remove io.github.mortymerio.g604 --yes
```

To also remove saved local presets, macros, and custom profile names:
```bash
rm -rf ~/.config/omarchy/g604
```

---

## License

MIT — see [LICENSE](LICENSE).
