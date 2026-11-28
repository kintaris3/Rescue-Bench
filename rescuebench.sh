#!/usr/bin/env bash

# Colors for terminal readability
BOLD='\033[1m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Global variables to hold results for the final exported report
RPT_MACHINE="Not scanned yet"
RPT_CPU="Not scanned yet"
RPT_RAM="Not scanned yet"
RPT_GPU="Not scanned yet"
RPT_DRIVES="Not scanned yet"
RPT_BATTERY="N/A (Desktop or not scanned)"
RPT_IDLE_TEMP="Not recorded"
RPT_CPU_TEST="Not run"
RPT_GPU_TEST="Not run"
RPT_RAM_TEST="Not run"

print_banner() {
    clear
    cat << "BANNER_EOF"
 ____                            ____                  _     
|  _ \ ___  ___  ___ _   _  ___ | __ )  ___ _ __   ___| |__  
| |_) / _ \/ __|/ __| | | |/ _ \|  _ \ / _ \ '_ \ / __| '_ \ 
|  _ <  __/\__ \ (__| |_| |  __/| |_) |  __/ | | | (__| | | |
|_| \_\___||___/\___|\__,_|\___||____/ \___|_| |_|\___|_| |_|
                                                             
        /\_/\
       ( o.o )   "Let's put this hardware through its paces!"
        > ^ <

        Code written by Christopher G. Pitts Jr.
        More open-source Linux tools: https://github.com/kintaris3
BANNER_EOF
    echo ""
}

pause_prompt() {
    echo ""
    read -p "Press Enter to return to the RescueBench Menu..."
}

# Cross-distro helper to ensure bench tools are installed
ensure_bench_tools() {
    local MISSING=()
    command -v stress-ng >/dev/null 2>&1 || MISSING+=("stress-ng")
    command -v memtester >/dev/null 2>&1 || MISSING+=("memtester")
    command -v s-tui >/dev/null 2>&1 || MISSING+=("s-tui")
    command -v smartctl >/dev/null 2>&1 || MISSING+=("smartmontools")
    command -v sensors >/dev/null 2>&1 || MISSING+=("lm-sensors")
    command -v glmark2 >/dev/null 2>&1 || MISSING+=("glmark2")

    if [ ${#MISSING[@]} -gt 0 ]; then
        echo -e "${YELLOW}Missing bench utilities detected:${NC} ${MISSING[*]}"
        read -p "Install missing bench tools automatically now? [Y/n]: " INST_TOOLS
        if [[ "${INST_TOOLS:-Y}" =~ ^[Yy]$ ]]; then
            sudo -v
            if command -v apt >/dev/null 2>&1; then
                sudo apt update && sudo apt install -y "${MISSING[@]}" dmidecode upower
            elif command -v dnf >/dev/null 2>&1; then
                sudo dnf install -y "${MISSING[@]}" dmidecode upower
            fi
            sudo sensors-detect --auto >/dev/null 2>&1 || true
            echo -e "${GREEN}Bench utilities ready!${NC}\n"
        fi
    fi
}

get_current_cpu_temp() {
    if command -v sensors >/dev/null 2>&1; then
        sensors 2>/dev/null | grep -E "Package id 0:|Tctl:|Core 0:|temp1:" | head -n 1 | awk '{print $2, $3}' | tr -d '+'
    else
        echo "Unavailable"
    fi
}

# --- MODULE 1: FULL HARDWARE INVENTORY & SMART HEALTH ---
hardware_inventory() {
    print_banner
    echo -e "${BOLD}${CYAN}=== [1] Hardware Inventory & Drive SMART Health ===${NC}"
    ensure_bench_tools
    sudo -v

    RPT_MACHINE=$(cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null || echo "Custom / Unknown PC")
    CPU_MODEL=$(lscpu | grep "Model name:" | sed 's/Model name:[ \t]*//')
    CPU_THREADS=$(nproc)
    RPT_CPU="${CPU_MODEL} (${CPU_THREADS} Threads)"

    RAM_TOTAL=$(free -h | awk '/^Mem:/{print $2}')
    RAM_SPEED=$(sudo dmidecode -t memory 2>/dev/null | grep -E "Speed:|Configured Memory Speed:" | grep -v "Unknown" | head -n 1 | awk '{print $2, $3}')
    RPT_RAM="${RAM_TOTAL} ${RAM_SPEED:+@ $RAM_SPEED}"

    RPT_GPU=$(lspci | grep -iE "vga|3d|display" | sed 's/.*: //' | paste -sd " / " -)
    RPT_IDLE_TEMP=$(get_current_cpu_temp)

    echo -e "${YELLOW}Machine:${NC}      $RPT_MACHINE"
    echo -e "${YELLOW}CPU:${NC}          $RPT_CPU"
    echo -e "${YELLOW}Memory:${NC}       $RPT_RAM"
    echo -e "${YELLOW}GPU:${NC}          $RPT_GPU"
    echo -e "${YELLOW}Idle Temp:${NC}    $RPT_IDLE_TEMP"

    echo -e "\n${YELLOW}--- Storage Drives & SMART Health ---${NC}"
    RPT_DRIVES=""
    for dev in $(lsblk -d -n -o NAME,TYPE | awk '$2=="disk"{print "/dev/"$1}'); do
        MODEL=$(lsblk -d -n -o MODEL "$dev" | xargs)
        SIZE=$(lsblk -d -n -o SIZE "$dev" | xargs)
        if command -v smartctl >/dev/null 2>&1; then
            HEALTH=$(sudo smartctl -H "$dev" 2>/dev/null | grep -iE "result:|status:" | awk -F: '{print $2}' | xargs)
            HOURS=$(sudo smartctl -A "$dev" 2>/dev/null | grep -iE "Power_On_Hours|Power On Hours" | awk '{print $NF}' | head -n 1)
            LINE="$dev ($MODEL - $SIZE) | SMART: ${HEALTH:-N/A} ${HOURS:+| Hours: $HOURS}"
        else
            LINE="$dev ($MODEL - $SIZE)"
        fi
        echo "  $LINE"
        RPT_DRIVES+="$LINE\n"
    done

    if command -v upower >/dev/null 2>&1; then
        BAT_PATH=$(upower -e | grep -i battery | head -n 1)
        if [ -n "$BAT_PATH" ]; then
            BAT_CAP=$(upower -i "$BAT_PATH" | grep "capacity:" | awk '{print $2}')
            BAT_STATE=$(upower -i "$BAT_PATH" | grep "state:" | awk '{print $2}')
            RPT_BATTERY="Health Capacity: ${BAT_CAP:-Unknown} (State: ${BAT_STATE:-Unknown})"
            echo -e "\n${YELLOW}--- Battery Health ---${NC}"
            echo "  $RPT_BATTERY"
        fi
    fi
}

# --- MODULE 2: CPU & GPU STRESS TESTS ---
stress_tests() {
    print_banner
    echo -e "${BOLD}${CYAN}=== [2] CPU & GPU Thermal / Stability Stress Tests ===${NC}"
    ensure_bench_tools

    GPU_INFO=$(lspci | grep -iE "vga|3d|display" | sed 's/.*: //')
    echo -e "${YELLOW}Detected GPU:${NC} $GPU_INFO"
    if echo "$GPU_INFO" | grep -iqE "nvidia|radeon|amdgpu|arc"; then
        echo -e "${GREEN}Recommendation:${NC} Dedicated GPU detected! If this card was bought used or"
        echo "salvaged, running the GPU stress test is strongly recommended to check for"
        echo "dried thermal paste, overheating, or unstable clocks under load."
    else
        echo -e "${YELLOW}Recommendation:${NC} Integrated graphics detected. A CPU stress test is usually"
        echo "sufficient unless you specifically want to test display stability."
    fi
    echo ""

    echo "Select a Stress Test:"
    echo "  1) CPU Stress Test — 2 Minutes  (Quick thermal & repaste sanity check)"
    echo "  2) CPU Stress Test — 10 Minutes (Solid stability & cooling validation)"
    echo "  3) CPU Stress Test — 30 Minutes (Full burn-in for salvaged/rebuilt rigs)"
    echo "  4) GPU 3D Stress Test — 5 Minutes (Tests used/salvaged GPUs with glmark2)"
    echo "  5) Return to Main Menu"
    echo ""
    read -p "Enter your choice [1-5]: " ST_CHOICE

    case $ST_CHOICE in
        1|2|3)
            [ "$ST_CHOICE" == "1" ] && DUR=120 && LABEL="2-Min Quick Check"
            [ "$ST_CHOICE" == "2" ] && DUR=600 && LABEL="10-Min Validation"
            [ "$ST_CHOICE" == "3" ] && DUR=1800 && LABEL="30-Min Burn-In"

            START_TEMP=$(get_current_cpu_temp)
            echo -e "\n${CYAN}--> Starting ${LABEL} across $(nproc) CPU threads (Starting Temp: ${START_TEMP})...${NC}"
            echo "    Press Ctrl+C anytime if you need to abort early."

            stress-ng --cpu "$(nproc)" --timeout "${DUR}s" --metrics-brief &
            STRESS_PID=$!

            PEAK_NUM=0
            PEAK_STR="$START_TEMP"
            while kill -0 "$STRESS_PID" 2>/dev/null; do
                CUR=$(get_current_cpu_temp)
                NUM=$(echo "$CUR" | grep -oE '[0-9]+(\.[0-9]+)?' | head -n 1)
                if [ -n "$NUM" ] && awk "BEGIN {exit !($NUM > $PEAK_NUM)}"; then
                    PEAK_NUM="$NUM"
                    PEAK_STR="$CUR"
                fi
                sleep 3
            done
            wait "$STRESS_PID"
            STATUS=$?

            if [ $STATUS -eq 0 ]; then
                RPT_CPU_TEST="PASSED ($LABEL | Start: $START_TEMP -> Peak: $PEAK_STR)"
                echo -e "\n${GREEN}CPU Stress Test PASSED! Peak Temp recorded: ${BOLD}${PEAK_STR}${NC}"
            else
                RPT_CPU_TEST="INTERRUPTED OR FAILED ($LABEL | Peak: $PEAK_STR)"
                echo -e "\n${RED}CPU Stress Test ended early or reported errors (Peak Temp: ${PEAK_STR}).${NC}"
            fi
            ;;
        4)
            if ! command -v glmark2 >/dev/null 2>&1; then
                echo -e "${RED}glmark2 is not installed. Please install bench tools first.${NC}"
                return 1
            fi
            echo -e "\n${CYAN}--> Running 5-minute 3D GPU load loop (watch for screen artifacts or freezes)...${NC}"
            END_TIME=$((SECONDS + 300))
            GPU_FAIL=0
            while [ $SECONDS -lt $END_TIME ]; do
                glmark2 --off-screen >/dev/null 2>&1 || { GPU_FAIL=1; break; }
            done

            GPU_TEMP=$(sensors 2>/dev/null | grep -E "edge:|junction:|GPU" | head -n 1 | awk '{print $2}' | tr -d '+')
            if [ $GPU_FAIL -eq 0 ]; then
                RPT_GPU_TEST="PASSED (5-Min 3D Load | Temp: ${GPU_TEMP:-Stable})"
                echo -e "\n${GREEN}GPU 3D Stress Test PASSED! No crashes or driver resets.${NC}"
            else
                RPT_GPU_TEST="FAILED (Driver crash or error during 3D load)"
                echo -e "\n${RED}GPU Stress Test failed or crashed! Check GPU power cables and thermals.${NC}"
            fi
            ;;
        *)
            return 0
            ;;
    esac
}

# --- MODULE 3: RAM STABILITY SWEEP ---
ram_test() {
    print_banner
    echo -e "${BOLD}${CYAN}=== [3] RAM Stability Sweep (memtester) ===${NC}"
    echo "Tests free physical RAM for bad memory cells or unstable XMP/overclock"
    echo "profiles. Automatically reserves RAM for Ubuntu so your desktop won't freeze."
    echo ""
    ensure_bench_tools
    sudo -v

    AVAIL_MB=$(free -m | awk '/^Mem:/{print $7}')
    TEST_MB=$((AVAIL_MB - 1024))
    if [ "$TEST_MB" -lt 512 ]; then
        TEST_MB=512
    fi

    echo -e "Available Free RAM: ${YELLOW}${AVAIL_MB} MB${NC}"
    echo -e "Safe Test Allocation: ${GREEN}${TEST_MB} MB${NC}"
    echo ""
    read -p "Run 1 full memory validation pass on ${TEST_MB} MB now? [Y/n]: " RUN_RAM
    if [[ "${RUN_RAM:-Y}" =~ ^[Yy]$ ]]; then
        echo -e "\n${CYAN}--> Running memtester (${TEST_MB}M, 1 loop)...${NC}"
        if sudo memtester "${TEST_MB}M" 1; then
            RPT_RAM_TEST="PASSED (${TEST_MB} MB verified with 0 errors)"
            echo -e "\n${GREEN}RAM Stability Sweep PASSED with zero errors!${NC}"
        else
            RPT_RAM_TEST="FAILED (Memory errors detected!)"
            echo -e "\n${RED}WARNING: Memory errors detected! Test sticks individually.${NC}"
        fi
    fi
}

# --- MODULE 4: LIVE THERMAL & FREQUENCY DASHBOARD ---
live_dashboard() {
    ensure_bench_tools
    if command -v s-tui >/dev/null 2>&1; then
        s-tui
    else
        echo -e "${RED}s-tui is not installed.${NC}"
    fi
}

# --- MODULE 5: EXPORTABLE SPEC-SHEET & BENCH REPORT ---
export_report() {
    print_banner
    echo -e "${BOLD}${CYAN}=== [5] Export Bench Spec-Sheet & Health Report ===${NC}"

    # Run a quick silent inventory if the user hasn't run Module 1 yet
    if [ "$RPT_MACHINE" == "Not scanned yet" ]; then
        RPT_MACHINE=$(cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null || echo "Custom / Unknown PC")
        RPT_CPU="$(lscpu | grep 'Model name:' | sed 's/Model name:[ \t]*//') ($(nproc) Threads)"
        RPT_RAM=$(free -h | awk '/^Mem:/{print $2}')
        RPT_GPU=$(lspci | grep -iE "vga|3d|display" | sed 's/.*: //' | paste -sd " / " -)
        RPT_IDLE_TEMP=$(get_current_cpu_temp)
    fi

    OUT_DIR="$HOME/Desktop"
    [ ! -d "$OUT_DIR" ] && OUT_DIR="$HOME"
    REPORT_FILE="$OUT_DIR/RescueBench-Report-$(date +%Y-%m-%d_%H-%M).txt"

    cat << EOF > "$REPORT_FILE"
============================================================
                 RESCUEBENCH HARDWARE REPORT
============================================================
Generated:    $(date)
Machine:      $RPT_MACHINE
CPU:          $RPT_CPU
Memory:       $RPT_RAM
Graphics:     $RPT_GPU
Idle Temp:    $RPT_IDLE_TEMP
Battery:      $RPT_BATTERY

--- STORAGE DRIVES & SMART STATUS ---
$(echo -e "${RPT_DRIVES:-Run Module 1 to populate SMART drive details}")
--- BENCHMARK & STRESS TEST RESULTS ---
CPU Stress:   $RPT_CPU_TEST
GPU Stress:   $RPT_GPU_TEST
RAM Sweep:    $RPT_RAM_TEST
============================================================
Generated with RescueBench (https://github.com/kintaris3)
EOF

    echo -e "${GREEN}Report saved to:${NC} ${BOLD}${REPORT_FILE}${NC}\n"
    cat "$REPORT_FILE"
}

# --- MAIN MENU LOOP ---
while true; do
    print_banner
    echo -e "${BOLD}${CYAN}Select a RescueBench Operation:${NC}"
    echo "  1) Full Hardware Inventory & Drive SMART Health Check"
    echo "  2) CPU & GPU Thermal / Stability Stress Tests"
    echo "  3) RAM Stability Sweep (memtester)"
    echo "  4) Live Thermal & Clock Speed Dashboard (s-tui — press 'q' to exit)"
    echo "  5) Export Bench Spec-Sheet & Test Report to Desktop"
    echo "  6) Exit"
    echo ""
    read -p "Enter your choice [1-6]: " CHOICE

    case $CHOICE in
        1) hardware_inventory; pause_prompt ;;
        2) stress_tests; pause_prompt ;;
        3) ram_test; pause_prompt ;;
        4) live_dashboard ;;
        5) export_report; pause_prompt ;;
        6)
            echo "Exiting RescueBench. Happy benchmarking!"
            exit 0
            ;;
        *)
            echo -e "${RED}Invalid option. Please enter 1-6.${NC}"
            sleep 1
            ;;
    esac
done
