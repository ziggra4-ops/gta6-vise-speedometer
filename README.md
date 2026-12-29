# Frameless Speedometer with TCS & ABS

![Frameless Speedometer Cover](gta6_vise_speedometer_cover_1798541166977.jpg)

**Author:** ziggra4  
**Version:** `0.5.1`  
**Platform:** GTA VI (VISE — Luau Script Mod)  
**Main File:** `orange_speedometer.luau`

---

## Preview

![In-Game Night Screenshot](screen.jpg)

---

## Overview

A clean, frameless speedometer and driving-assist HUD for **GTA VI (VISE)**.  
Designed to blend naturally into the screen with sharp vector-crisp gauges, smooth animations, real-time vehicle telemetry, and functional **TCS/ESP** (Traction & Stability Control) and **ABS** (Anti-lock Braking System).

---

## Features

- **Frameless Tachometer:** Dynamic RPM arc and redline automatically adapted to each vehicle's class, available gears, and estimated top speed. Reads real engine RPM (`VEHICLE::GET_VEHICLE_ENVEFF_SCALE`) with a smooth simulation fallback.
- **Digital Speedometer (`KM/H` / `MPH`):** Large, high-contrast readout with custom font support and a built-in vector 7-segment fallback. Switch live between **`KM/H`** and **`MPH`** with **`Shift + L`** — your preference is saved automatically via `vise.storage` (internal TCS/ABS/RPM physics stay unaffected).
- **Analog Fuel Gauge:** Live fuel level needle with `E`/`F` markings, fuel pump icon, amber low-fuel warning (`<= 30%`), and pulsing red reserve warning (`<= 15%`).
- **2×2 Status Icon Panel:**
  - **Headlights:** Off (dim), Low Beam (green), High Beam (blue).
  - **Wipers:** Automatically activates and animates during rain using live game rain level (`MISC::GET_RAIN_LEVEL`).
  - **ABS (ON by default):** Prevents wheel lockup, skidding, and fishtailing during regular braking (`S`). Pulses brake pressure (~14 Hz), boosts tire friction while braking, dampens lateral slip, and delivers consistent straight-line deceleration (~10.5 m/s²). Does **not** interfere with the handbrake (`Space`), reversing, or `W + S` burnouts. Flashes amber while actively intervening.
  - **TCS / ESP (OFF by default):** Built for tuned and high-torque vehicles. Prevents excessive wheelspin on launch, limits screaming redline RPM under acceleration, cancels burnouts while active, and dampens sideways oversteer/skidding (`> 6.5°` slip angle) while preserving forward momentum. Flashes amber while actively intervening.
- **Optional Vehicle Brand Logo:** Displays a subtle watermark PNG logo inside the tachometer if matching files are placed in `scripts/vehicle_logos/`.
- **Wheelie Mod Integration:** Broadcasts its screen geometry and styling via `vise.events` (`orange_speedometer:heartbeat` / `orange_speedometer:unloaded`) so compatible mods (such as `wheelie_all.luau`) automatically dock a matching curved arc gauge above the tachometer.
- **Smart Visibility:** Active on cars, motorcycles, and quadbikes. Automatically hides on foot, in pause menus, cutscenes, player switches, cinematic/idle cameras, screen fades, radio wheel, inside 14 GTA VI tuning workshops/garages (when speed `<= 30 km/h`), and in boats, planes, helicopters, trains, or bicycles. Also syncs `hidden`/`enabled` state immediately with companion mods (`wheelie_all.luau`).
- **Safe Cleanup on Unload:** Automatically restores brake, friction, and top-speed modifiers when disabled, switching vehicles, or unloading.

> **Note:** Turn signal indicators are temporarily disabled in this release (`show_turn_signals = false`) and are planned for a future update.

---

## Controls

| Key | Action | Default State |
|---|---|---|
| `J` | Toggle **TCS / ESP** (Traction & Stability Control) | `OFF` |
| `K` | Toggle **ABS** (Anti-lock Braking System) | `ON` |
| `L` | Show / Hide Speedometer HUD | `ON` |
| `Shift + L` | Switch Speed Units (**`KM/H`** / **`MPH`**, saved automatically) | `KM/H` |
| `Shift + +` *(or `Shift + Numpad +`)* | Toggle Debug Overlay | `OFF` |
| `F11` | Save baseline snapshot for `CHG:` diff (visible inside Debug Overlay) | — |

---

## Requirements

- **GTA VI** with **VISE** (Luau script runtime enabled)

---

## Installation

1. Extract the mod archive.
2. Copy `orange_speedometer.luau` into your VISE `scripts` folder:
   ```text
   <GTA VI / VISE folder>\scripts\orange_speedometer.luau
   ```
3. *(Optional — recommended font)* If you have the `vo-tacho-assets` folder (containing `BarlowSemiCondensed-SemiBold.ttf`), copy it to:
   ```text
   <GTA VI / VISE folder>\scripts\vo-tacho-assets\
   ```
   If omitted, the script automatically falls back to available system fonts or the built-in vector display.
4. *(Optional — vehicle logos)* Place PNG brand logos in:
   ```text
   <GTA VI / VISE folder>\scripts\vehicle_logos\
   ```
   You can map custom filenames to vehicle model names or hashes using `CFG.logo_map` inside `orange_speedometer.luau`.
5. Launch the game and enter any car, motorcycle, or quadbike — the speedometer appears automatically in the bottom-right corner.

---

## Configuration / Customization

All visual and driving-assist settings are located in the `CFG` table at the top of `orange_speedometer.luau`:

- **Layout & Style:** `size`, `margin_right`, `margin_bottom`, `alpha_main`, `alpha_off`, `driver_only`
- **Speed Units:** `use_mph_default` (`false` = `KM/H`, `true` = `MPH`), `unit_key` (`0x4C`), `unit_mod_vk` (`0x10`)
- **Auto-Hide:** `hide_in_pause`, `hide_in_cinematic`, `hide_in_workshops`, `hide_in_radio_wheel`, `hide_in_phone`, `workshop_hide_max_kmh` (`30.0`), `workshop_markers` (14 GTA VI tuning workshops), `sample_stale_ms` (`220`)
- **Fuel Warnings:** `reserve_fraction` (`0.15`), `warn_fraction` (`0.30`), `show_fuel_liters`
- **TCS / ESP Tuning:**
  - `tcs_default_on` (`false`)
  - `tcs_friction_val` (`1.80`) — tire friction multiplier when TCS is ON
  - `tcs_launch_assist` (`true`), `tcs_launch_max_kmh` (`60.0`), `tcs_launch_min_acc` (`4.2`), `tcs_launch_tgt_acc` (`5.8`)
  - `tcs_slip_angle_deg` (`6.5`), `tcs_lat_damp` (`5.2`)
  - `tcs_rpm_limit_frac` (`0.70`), `tcs_rpm_cut_pct` (`-45.0`)
- **ABS Tuning:**
  - `abs_default_on` (`true`)
  - `abs_friction_val` (`2.20`)
  - `abs_target_decel` (`10.5` m/s²)
  - `abs_lat_damp` (`8.5`)
  - `abs_pulse_hz` (`14.0`)
- **Headlights & Wipers:** `headlight_low_min`, `headlight_high_min`, `wipers_from_rain`, `wipers_rain_threshold`
- **Hotkeys:** `tcs_key`, `abs_key`, `toggle_key`, `unit_key`, `unit_mod_vk`, `debug_key`, `debug_key_numpad`, `debug_mod_vk`, `snapshot_key`

---

## Uninstallation

1. Delete `orange_speedometer.luau` from `<GTA VI / VISE folder>\scripts\`.
2. *(Optional)* Delete `vo-tacho-assets\` and `vehicle_logos\` if they are not used by any other scripts.

---

## Troubleshooting

- **Speedometer does not appear:**
  - Make sure `orange_speedometer.luau` is placed inside `<GTA VI / VISE folder>\scripts\`.
  - Press **`L`** in case the HUD was toggled off.
  - Check `vise.log` for `[orange_speedometer] v0.5.1 Loaded OK`.
- **Speedometer hidden unexpectedly:**
  - Press `Shift + +` to open the Debug Overlay and inspect `hide=...` to see which auto-hide condition triggered.
- **Headlight state looks inaccurate on a specific vehicle/build:**
  - Press `Shift + +` to open the Debug Overlay and inspect `hl=<ret>(<b1>,<b2>) ls=<ret>(<b1>,<b2>)`. Adjust `headlight_low_min` / `headlight_high_min` in `CFG` if needed.
- **Want stronger or softer TCS / ABS:**
  - Tune `tcs_friction_val`, `tcs_launch_tgt_acc`, `tcs_rpm_limit_frac`, or `abs_target_decel` in `CFG`, then reload the script.

---

## Changelog

### v0.5.1
- Added **MPH mode** with live **`KM/H` / `MPH`** switching via **`Shift + L`**.
- Saved the selected speed unit persistently via `vise.storage` (internal TCS/ABS/RPM calculations stay in `km/h`).
- Changed the HUD show/hide toggle key from **`F9`** to **`L`** (avoids conflict with the Vodka `F9` overlay). Holding `Shift + L` switches units without hiding the HUD.
- Improved auto-hide: now hides automatically inside **14 GTA VI tuning workshops/garages** (at `<= 30 km/h`), cinematic/idle cameras, screen fades, radio wheel (`vo-tacho:radio-open`), and optional phone visibility (`vo-tacho:phone-visible`).
- Lowered `sample_stale_ms` (`400 ms` → `220 ms`) and emitted immediate `orange_speedometer:heartbeat` updates on `enabled`/`hidden` changes so companion mods (such as `wheelie_all.luau`) stay in sync.
- Added `unit=` and `hide=` diagnostics to the `Shift + +` debug overlay.
- Validated clean on **VISE v1.2.1** (`0 error(s), 0 warning(s)`).

### v0.5.0
- Initial public release with frameless tachometer, analog fuel gauge, headlights/wipers status icons, TCS/ESP (`J`), ABS (`K`), optional vehicle brand logos, and `wheelie_all.luau` curved arc integration.

---

## Credits

- **Author:** ziggra4
- **Framework:** VISE Luau runtime for GTA VI
