#!/bin/bash

RED='\e[31m'
GREEN='\e[32m'
YELLOW='\e[33m'
BLUE='\e[34m'
CYAN='\e[36m'
WHITE='\e[37m'
BOLD='\e[1m'
DIM='\e[2m'
RESET='\e[0m'

# Default values
IP=$1
SCAN_MODE=${2:-"common"}  # common, all, or custom
CUSTOM_PORTS=""
TIMEOUT=2

# Common ports (most widely used)
COMMON_PORTS=(21 22 23 25 53 80 110 135 139 143 443 445 993 995 1723 3306 3389 5432 5900 8080)

# Trap Ctrl+C for clean exit
trap 'echo -e "\n\n${YELLOW}⚠ Scan interrupted by user${RESET}"; exit 0' INT

# Function to display usage
show_usage() {
    echo -e "${YELLOW}Usage:${RESET}"
    echo -e "  ./port_scanner.sh [ip_address] [mode] [custom_ports]"
    echo -e ""
    echo -e "${YELLOW}Modes:${RESET}"
    echo -e "  ${GREEN}common${RESET}     - Scan common ports (${COMMON_PORTS[*]})"
    echo -e "  ${GREEN}all${RESET}        - Scan all ports (1-65535) - WARNING: Time consuming!"
    echo -e "  ${GREEN}custom${RESET}     - Scan specified ports (provide comma-separated list)"
    echo -e ""
    echo -e "${YELLOW}Examples:${RESET}"
    echo -e "  ./port_scanner.sh 192.168.1.1 common"
    echo -e "  ./port_scanner.sh 192.168.1.1 all"
    echo -e "  ./port_scanner.sh 192.168.1.1 custom 22,80,443,8080"
    echo -e "  ./port_scanner.sh 192.168.1.1 custom 1-1000"
    echo -e ""
    echo -e "${DIM}Press Ctrl+C at any time to quit${RESET}"
    exit 1
}

# Check if IP is provided
if [[ -z $IP ]]; then
    echo -e "${RED}Error: IP address required${RESET}"
    show_usage
fi

# Parse custom ports if mode is custom
if [[ $SCAN_MODE == "custom" ]]; then
    CUSTOM_PORTS=$3
    if [[ -z $CUSTOM_PORTS ]]; then
        echo -e "${RED}Error: Custom ports required for custom mode${RESET}"
        show_usage
    fi
fi

# Validate IP format (basic check)
if ! [[ $IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
    echo -e "${RED}Error: Invalid IP address format${RESET}"
    exit 1
fi

# Function to expand port ranges (e.g., 1-1000)
expand_ports() {
    local port_spec=$1
    local ports=()
    
    # Split by comma
    IFS=',' read -ra PARTS <<< "$port_spec"
    
    for part in "${PARTS[@]}"; do
        if [[ $part =~ ^([0-9]+)-([0-9]+)$ ]]; then
            # It's a range
            start=${BASH_REMATCH[1]}
            end=${BASH_REMATCH[2]}
            for ((i=start; i<=end; i++)); do
                ports+=($i)
            done
        else
            # Single port
            ports+=($part)
        fi
    done
    
    echo "${ports[@]}"
}

# Determine which ports to scan
case $SCAN_MODE in
    common)
        PORTS_TO_SCAN=("${COMMON_PORTS[@]}")
        MODE_LABEL="Common"
        MODE_COLOR=$GREEN
        MODE_ICON="●"
        ;;
    all)
        # For all ports, use a range
        PORTS_TO_SCAN=($(seq 1 65535))
        MODE_LABEL="Full"
        MODE_COLOR=$YELLOW
        MODE_ICON="◉"
        echo -e "${YELLOW}⚠ Full port scan will take several minutes${RESET}"
        read -p "Continue? (y/N): " confirm
        if [[ ! $confirm =~ ^[Yy]$ ]]; then
            echo -e "${YELLOW}Scan cancelled${RESET}"
            exit 0
        fi
        ;;
    custom)
        PORTS_TO_SCAN=($(expand_ports "$CUSTOM_PORTS"))
        MODE_LABEL="Custom"
        MODE_COLOR=$CYAN
        MODE_ICON="◆"
        ;;
    *)
        echo -e "${RED}Error: Unknown mode '$SCAN_MODE'${RESET}"
        show_usage
        ;;
esac

# ============================================
# CLEAN SIMPLE HEADER - No complex boxes
# ============================================
clear
echo -e "${BOLD}${WHITE}PORT SCANNER${RESET} ${DIM}v1.0${RESET}"
echo -e "${DIM}──────────────────────────────────────────────────${RESET}"
echo -e "${WHITE}Target:${RESET}  ${CYAN}${IP}${RESET}"
echo -e "${WHITE}Mode:${RESET}    ${MODE_COLOR}${MODE_LABEL}${RESET} ${DIM}(${SCAN_MODE})${RESET}  ${WHITE}Ports:${RESET} ${YELLOW}${#PORTS_TO_SCAN[@]}${RESET}"
echo -e "${WHITE}Started:${RESET} ${DIM}$(date '+%H:%M:%S')${RESET}  ${WHITE}Timeout:${RESET} ${DIM}${TIMEOUT}s${RESET}  ${DIM}[Ctrl+C to quit]${RESET}"
echo -e "${DIM}──────────────────────────────────────────────────${RESET}"
echo

# Check port function - FIXED FLICKERING
check_port() {
    local portNumber=$1
    local total=$2
    local current=$3
    
    # Show progress for large scans
    if [[ $SCAN_MODE == "all" ]] || [[ ${#PORTS_TO_SCAN[@]} -gt 50 ]]; then
        local percent=$((current * 100 / total))
        local bar_len=40
        local filled=$((percent * bar_len / 100))
        
        # Build the entire line at once to reduce flickering
        local line=""
        line+="${WHITE}[${RESET}"
        for ((i=0; i<bar_len; i++)); do
            if [[ $i -lt $filled ]]; then
                line+="${GREEN}━${RESET}"
            else
                line+="${DIM}─${RESET}"
            fi
        done
        line+="${WHITE}]${RESET} ${YELLOW}%3d%%${RESET} ${DIM}${current}/${total}${RESET} ${CYAN}${portNumber}${RESET}    "
        
        # Use printf with \r and clear to end of line
        printf "\r\033[K$line" "$percent"
    else
        echo -ne "${WHITE}▶${RESET} ${CYAN}Port ${portNumber}${RESET} "
    fi
    
    # Try to connect with timeout
    if timeout $TIMEOUT nc -zv $IP $portNumber 2>&1 | grep -q "succeeded\|open"; then
        if [[ $SCAN_MODE == "all" ]] || [[ ${#PORTS_TO_SCAN[@]} -gt 50 ]]; then
            # Build success line
            local line=""
            line+="${WHITE}[${RESET}"
            for ((i=0; i<40; i++)); do
                line+="${GREEN}━${RESET}"
            done
            line+="${WHITE}]${RESET} ${GREEN}%3d%%${RESET} ${GREEN}✓ ${portNumber}${RESET}    "
            printf "\r\033[K$line\n" "$percent"
        else
            echo -e "${GREEN}✓ OPEN${RESET}"
        fi
        return 0
    else
        if [[ $SCAN_MODE != "all" ]] && [[ ${#PORTS_TO_SCAN[@]} -le 50 ]]; then
            echo -e "${RED}✗ CLOSED${RESET}"
        fi
        return 1
    fi
}

# Keep track of open ports
open_ports=()
total_ports=${#PORTS_TO_SCAN[@]}
current=0

# Scan ports
for port in "${PORTS_TO_SCAN[@]}"; do
    ((current++))
    if check_port $port $total_ports $current; then
        open_ports+=($port)
    fi
done

# If progress bar was used, add newline
if [[ $SCAN_MODE == "all" ]] || [[ ${#PORTS_TO_SCAN[@]} -gt 50 ]]; then
    echo
fi

# ============================================
# CLEAN RESULTS
# ============================================
echo
echo -e "${DIM}──────────────────────────────────────────────────${RESET}"
echo -e "${BOLD}${GREEN}SCAN COMPLETE${RESET}"
echo -e "${DIM}──────────────────────────────────────────────────${RESET}"

if [[ ${#open_ports[@]} -eq 0 ]]; then
    echo -e "${RED}✗ No open ports found${RESET}"
else
    echo -e "${GREEN}✓ ${WHITE}${#open_ports[@]} port(s) open${RESET}"
    echo -e "${DIM}──────────────────────────────────────────────────${RESET}"
    
    # Show open ports with services
    if [[ ${#open_ports[@]} -le 10 ]]; then
        # Single line for few ports
        for port in "${open_ports[@]}"; do
            # Service name
            service=""
            case $port in
                21) service="FTP";; 22) service="SSH";; 23) service="Telnet";;
                25) service="SMTP";; 53) service="DNS";; 80) service="HTTP";;
                110) service="POP3";; 135) service="RPC";; 139) service="NetBIOS";;
                143) service="IMAP";; 443) service="HTTPS";; 445) service="SMB";;
                993) service="IMAPS";; 995) service="POP3S";; 1723) service="PPTP";;
                3306) service="MySQL";; 3389) service="RDP";; 5432) service="PostgreSQL";;
                5900) service="VNC";; 8080) service="HTTP-Alt";;
                *) service="";;
            esac
            if [[ -n $service ]]; then
                echo -e "  ${GREEN}${port}${RESET} ${DIM}(${service})${RESET}"
            else
                echo -e "  ${GREEN}${port}${RESET}"
            fi
        done
    else
        # Grid for many ports
        cols=4
        count=0
        for port in "${open_ports[@]}"; do
            printf "${GREEN}%6s${RESET} " "$port"
            ((count++))
            if (( count % cols == 0 )); then
                echo
            fi
        done
        echo
    fi
fi

echo -e "${DIM}──────────────────────────────────────────────────${RESET}"
echo -e "${DIM}Total scanned: ${total_ports}  |  Open: ${#open_ports[@]}${RESET}"

# Optional: Save results to file
if [[ ${#open_ports[@]} -gt 0 ]]; then
    echo
    read -p "$(echo -e ${DIM}Save results to file? [y/N]: ${RESET})" save
    if [[ $save =~ ^[Yy]$ ]]; then
        filename="scan_${IP}_$(date +%Y%m%d_%H%M%S).txt"
        {
            echo "PORT SCAN RESULTS"
            echo "─────────────────"
            echo "Target: $IP"
            echo "Mode:   $SCAN_MODE"
            echo "Date:   $(date)"
            echo "Open:   ${#open_ports[@]} ports"
            echo "─────────────────"
            for port in "${open_ports[@]}"; do
                echo "  ✓ $port"
            done
        } > "$filename"
        echo -e "${GREEN}✓ Saved to${RESET} ${CYAN}$filename${RESET}"
    fi
fi

echo
echo -e "${DIM}Press any key to exit...${RESET}"
read -n 1 -s