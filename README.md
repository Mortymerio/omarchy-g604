# Logitech G604 — Omarchy Shell Plugin

A native Quickshell / QML bar widget and configuration panel for **Omarchy** to control the **Logitech G604 Lightspeed** (and other `libratbag`-supported Logitech G / gaming mice) directly from the desktop bar.

![Logitech G604 Omarchy Plugin Preview](preview.png)

## Features

- **Bar Widget**: Shows mouse icon, active DPI (or battery %), low-battery urgent indicator, and rich plain-text tooltip.
  - **Left click**: Toggle configuration panel
  - **Right click**: Cycle enabled onboard profiles
  - **Middle click**: Refresh device & battery state
- **Onboard Profiles (1–5)**: Switch active profile, enable/disable slots, and rename profiles directly in the mouse's onboard memory.
- **DPI Stages & Polling Rate**: Adjust all 5 DPI stages (`100–16000 DPI` in `50 DPI` steps), pick the active stage, enable/disable individual stages, and switch report rate (`125 / 250 / 500 / 1000 Hz`).
- **15-Button Remapping**: Dedicated G604 grouping (**Thumb Grid G4–G9**, **Top & DPI**, **Scroll Wheel**, **Primary**). Assign:
  - Mouse buttons (`1–8`)
  - Keyboard keys (live key capture or quick picker including `F13–F24` for Hyprland bindings and media keys)
  - Special hardware actions (DPI Up/Down, Profile Cycle, Wheel Tilt, Double Click, Battery LED)
  - Saved hardware macros
  - Disabled (`none`)
- **Hardware Macro Recorder & Library**: Record real key press/release sequences with millisecond delays, insert manual `+50ms` waits, save reusable macros, and write them straight into the mouse's onboard memory.
- **Unlimited Local Presets**: Save any profile (DPIs + Polling Rate + all 15 buttons & macros) to `~/.config/omarchy/g604/presets/` and load it into any onboard slot at any time.
- **Native HID++ Battery Telemetry**: Reads battery status directly from `/sys/class/power_supply/hidpp_battery_*` (supports both numeric `%` and AA `capacity_level` states like `Full`, `High`, `Normal`, `Low`, `Critical`).
- **IPC Control**: Control profiles and DPI from Hyprland keybindings via `omarchy-shell io.github.mortymerio.g604 <action>`.
- **Live Theme & i18n**: Follows Omarchy's active theme, animations (`Style.duration`), and language (`en`, `es`) without restarting the shell.

## Requirements

1. **Logitech G604 connected via its Lightspeed USB receiver** (`046d:c539` / `046d:4085`) in **Onboard Memory Mode**. *(Bluetooth mode has limited onboard write support in `libratbag`.)*
2. **`libratbag`** (`ratbagd` systemd service):
   ```bash
   sudo pacman -S libratbag
   sudo systemctl enable --now ratbagd
   ```
3. Python 3 with PyGObject (`python-gobject`, pre-installed on Omarchy).

> **Note:** If `ratbagd` is not installed yet, the panel displays the setup command and includes a built-in **Demo Mode** so you can explore the full UI immediately.

## Installation

### From GitHub (Omarchy CLI)
```bash
omarchy plugin add https://github.com/mortymerio/omarchy-g604.git --enable
```

### Local / Manual Install
```bash
cp -r . ~/.config/omarchy/plugins/io.github.mortymerio.g604
omarchy plugin validate ~/.config/omarchy/plugins/io.github.mortymerio.g604
omarchy bar put io.github.mortymerio.g604 --section right
```

## Hyprland IPC Shortcuts (Optional)

Bind hotkeys in `~/.config/hypr/bindings.conf`:
```conf
bindd = SUPER ALT, M, Toggle G604 Panel, exec, omarchy-shell io.github.mortymerio.g604 toggle
bindd = SUPER ALT, P, Next G604 Profile, exec, omarchy-shell io.github.mortymerio.g604 nextProfile
bindd = SUPER ALT, D, Next G604 DPI, exec, omarchy-shell io.github.mortymerio.g604 nextDpi
```

For host-level macros (launching apps or running shell scripts), map any G604 thumb button (e.g., `G4–G9`) to `KEY_F13`–`KEY_F24` in the **Buttons** tab and bind `F13`–`F24` in Hyprland.

## Removal

```bash
omarchy plugin remove io.github.mortymerio.g604 --yes
```

Saved local presets and macros live in `~/.config/omarchy/g604/` and can be removed manually if desired.

## Development & Tests

```bash
# Run backend & QML safety unit tests
python3 tests/test_backend.py
python3 tests/test_qml_safety.py

# Validate Omarchy manifest
omarchy plugin validate .

# Render bar widget preview
omarchy agent look plugin . --set connected=true --set demoMode=true --out preview.png
```

## License

MIT — see [LICENSE](LICENSE).
