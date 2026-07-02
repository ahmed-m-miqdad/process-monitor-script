#!/bin/bash

CHECK_INTERVAL=5                    
CPU_THRESHOLD=80                    
MEM_THRESHOLD=80                    
LOG_FILE="/var/log/process_monitor_script.log"
ALERT_EMAIL="your_email@example.com" 

CHECKS_RUN=0
ALERTS_TRIGGERED=0
RESTARTS_ATTEMPTED=0

if [ "$EUID" -ne 0 ]; then
    echo "Error: This script must be run as root." >&2
    exit 1
fi

log_message() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date "+%Y-%m-%d %H:%M:%S")
    echo "[$timestamp] [$level] $message" | tee -a "$LOG_FILE"
}

generate_report() {
    if [ ! -f "$LOG_FILE" ]; then
        echo "Error: Log file '$LOG_FILE' does not exist yet. No history to report."
        exit 1
    fi

    echo "=================================================="
    echo "             PROCESS MONITOR REPORT               "
    echo "=================================================="
    echo "Log File Analyzed: $LOG_FILE"
    echo "Since: $(head -n 1 "$LOG_FILE" | cut -d']' -f1 | tr -d '[')"
    echo "--------------------------------------------------"
    
    local total_alerts=$(grep -c "\[ALERT\]" "$LOG_FILE")
    local total_warnings=$(grep -c "\[WARNING\]" "$LOG_FILE")
    local total_restarts=$(grep -c "\[ACTION\]" "$LOG_FILE")
    local failed_restarts=$(grep -c "\[ERROR\] Failed to execute" "$LOG_FILE")

    echo "Total Alerts (Process Dead): $total_alerts"
    echo "Total Warnings (Resource Spikes): $total_warnings"
    echo "Total Restart Actions Taken: $total_restarts"
    echo "Total Failed Restarts: $failed_restarts"
    echo "--------------------------------------------------"
    echo "Recent Incident Log History (Last 10 Critical Events):"
    grep -E "\[ALERT\]|\[WARNING\]|\[ACTION\]|\[ERROR\]" "$LOG_FILE" | tail -n 10
    echo "=================================================="
}

send_email_alert() {
    local process="$1"
    
    if [ "$ALERT_EMAIL" == "your_email@example.com" ]; then
        log_message "WARNING" "Email alert skipped. ALERT_EMAIL configuration is still set to placeholder."
        return 0
    fi

    local subject="Alert: $process was restarted on $(hostname)"
    local body="The process monitor script detected that '$process' was dead.\n\nAn automatic restart via 'systemctl restart $process' was executed at $(date).\n\nPlease check the logs at $LOG_FILE for details."
    
    echo -e "$body" | mail -s "$subject" "$ALERT_EMAIL" 2>/dev/null
    if [ $? -eq 0 ]; then
        log_message "INFO" "Email alert successfully sent to $ALERT_EMAIL"
    else
        log_message "ERROR" "Failed to send email alert. Is the 'mail' utility configured?"
    fi
}

get_process_pids() {
    pgrep -x "$1"
}

cleanup_and_exit() {
    echo -e "\n"
    log_message "INFO" "Stopping gracefully..."
    echo "----------------------------------------"
    echo "Runtime Monitoring Summary:"
    echo "  - Total Individual Checks Performed: $CHECKS_RUN"
    echo "  - Resource Alerts Raised: $ALERTS_TRIGGERED"
    echo "  - Auto-Restarts Attempted: $RESTARTS_ATTEMPTED"
    echo "----------------------------------------"
    exit 0
}

trap cleanup_and_exit SIGINT SIGTERM

PROCESSES=()
RUN_REPORT=false

for arg in "$@"; do
    if [ "$arg" == "--report" ]; then
        RUN_REPORT=true
    else
        PROCESSES+=("$arg")
    fi
done

if [ "$RUN_REPORT" = true ]; then
    generate_report
    exit 0
fi

if [ ${#PROCESSES[@]} -eq 0 ]; then
    echo "Usage: $0 [--report] or $0 <process1> [process2] [process3] ..."
    echo "Example: $0 nginx mysql apache2"
    exit 1
fi

log_message "INFO" "Starting Watchdog for: ${PROCESSES[*]}"
log_message "INFO" "Settings: Interval=${CHECK_INTERVAL}s | CPU Limit=${CPU_THRESHOLD}% | Mem Limit=${MEM_THRESHOLD}%"

while true; do
    for PROCESS_NAME in "${PROCESSES[@]}"; do
        ((CHECKS_RUN++))
        
        PIDS=$(get_process_pids "$PROCESS_NAME")
       
        if [ -z "$PIDS" ]; then
            log_message "ALERT" "Process '$PROCESS_NAME' is NOT running!"
            
            ((RESTARTS_ATTEMPTED++))
            log_message "ACTION" "Attempting to restart '$PROCESS_NAME' via systemctl..."
            
            if systemctl restart "$PROCESS_NAME" >/dev/null 2>&1; then
                sleep 1
                if [ -n "$(get_process_pids "$PROCESS_NAME")" ]; then
                    log_message "INFO" "Successfully restarted '$PROCESS_NAME'."
                    send_email_alert "$PROCESS_NAME"
                else
                    log_message "ERROR" "Systemctl executed, but '$PROCESS_NAME' failed to stay alive."
                fi
            else
                log_message "ERROR" "Failed to execute 'systemctl restart $PROCESS_NAME'."
            fi
        else
        
            TOTAL_CPU=0
            TOTAL_MEM=0

            for pid in $PIDS; do
                read -r cpu mem <<< "$(ps -p "$pid" -o %cpu,%mem --no-headers 2>/dev/null)"
                
                if [ -n "$cpu" ] && [ -n "$mem" ]; then
                    TOTAL_CPU=$(awk "BEGIN {print $TOTAL_CPU + $cpu}")
                    TOTAL_MEM=$(awk "BEGIN {print $TOTAL_MEM + $mem}")
                fi
            done

            if awk "BEGIN {exit !($TOTAL_CPU > $CPU_THRESHOLD)}"; then
                log_message "WARNING" "[$PROCESS_NAME] High CPU: ${TOTAL_CPU}% (Threshold: ${CPU_THRESHOLD}%)"
                ((ALERTS_TRIGGERED++))
            fi

            if awk "BEGIN {exit !($TOTAL_MEM > $MEM_THRESHOLD)}"; then
                log_message "WARNING" "[$PROCESS_NAME] High Mem: ${TOTAL_MEM}% (Threshold: ${MEM_THRESHOLD}%)"
                ((ALERTS_TRIGGERED++))
            fi
        fi
    done

    sleep "$CHECK_INTERVAL"
done