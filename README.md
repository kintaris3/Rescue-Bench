# RescueBench

A cross-distro hardware refurbish, stress-testing, SMART drive health check, and exportable spec-sheet generator for Linux—complete with a custom ASCII mascot.

![Preview](RB_Preview.png)

## Features
- **Full Hardware Inventory & SMART Health:** Automatically logs CPU model/threads, RAM capacity/speed, GPU details, idle temps, battery health capacity, and SSD/HDD SMART status & power-on hours.
- **CPU & GPU Thermal / Stability Stress Tests:** Run 2-, 10-, or 30-minute multi-threaded `stress-ng` CPU tests with live peak temperature tracking, plus a 5-minute `glmark2` 3D load test for salvaged or used GPUs.
- **Safe RAM Stability Sweep:** Automatically calculates free physical RAM (leaving breathing room so the desktop never freezes) and runs `memtester` to catch bad memory sticks or unstable XMP profiles.
- **Live Thermal & Frequency Dashboard:** Built-in launcher for `s-tui` to monitor per-core clocks, power draw, and temperatures in real time.
- **Exportable Bench Spec-Sheet:** Generates a clean, formatted `RescueBench-Report-YYYY-MM-DD.txt` file on your Desktop summarizing hardware specs, SMART health, and test results.
- **Cross-Distro Auto-Install:** Automatically detects and installs missing bench utilities via `apt` (Ubuntu/Debian/Mint) or `dnf` (Fedora/Nobara).

## Installation & Quick Start

### Option 1: Instant Run on Any Linux Distro (No Download Needed)
Run directly in your terminal on a live USB or installed system:
```bash
bash <(wget -qO- [https://raw.githubusercontent.com/kintaris3/RescueBench/main/rescuebench.sh](https://raw.githubusercontent.com/kintaris3/RescueBench/main/rescuebench.sh))
```

### Option 2: Install as a Desktop App on Ubuntu / Debian / Mint (`.deb`)
```bash
wget [https://github.com/kintaris3/RescueBench/releases/download/v1.0/RescueBench_v1.0.zip](https://github.com/kintaris3/RescueBench/releases/download/v1.0/RescueBench_v1.0.zip) && unzip RescueBench_v1.0.zip && sudo apt install ./RescueBench_v1.0/rescuebench_1.0_all.deb
```

### Option 3: Manual Download
1. Download `RescueBench_v1.0.zip` from the [Releases](https://github.com/kintaris3/RescueBench/releases) page.
2. Right-click `RescueBench_v1.0.zip` and select **Extract Here**.
3. Open the `RescueBench_v1.0` folder and double-click `rescuebench_1.0_all.deb` to install via App Center, or run `sudo apt install ./RescueBench_v1.0/rescuebench_1.0_all.deb`.
4. Press the **Super** key and launch **RescueBench**.

---

### More Open-Source Linux Tools by [kintaris3](https://github.com/kintaris3)
Check out **The Ultimate Ubuntu Suite** (`Kickstart`, `Updater`, `Rescue`, `Backup`, `Retro`, and `Revival`) at [github.com/kintaris3](https://github.com/kintaris3).
