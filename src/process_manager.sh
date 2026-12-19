#!/usr/bin/env bash

REPORT_PID_FILE="$PROJECT_ROOT/reports/background.pid"

start_background_report() {
    if [[ -f "$REPORT_PID_FILE" ]]; then
        local old; old=$(cat "$REPORT_PID_FILE")
        if kill -0 "$old" 2>/dev/null; then echo "Report process already running (PID $old)."; return; fi
    fi
    (sleep 2; generate_report >> "$LOG_DIR/application.log") &
    local pid=$!
    echo "$pid" > "$REPORT_PID_FILE"
    echo "Started background report process PID $pid"
}

background_status() {
    [[ -f "$REPORT_PID_FILE" ]] || { echo "No background process."; return; }
    local pid; pid=$(cat "$REPORT_PID_FILE")
    if kill -0 "$pid" 2>/dev/null; then ps -p "$pid" -o pid=,stat=,cmd=; else echo "Process $pid has completed."; fi
}

stop_background_report() {
    [[ -f "$REPORT_PID_FILE" ]] || { echo "No background process."; return; }
    local pid; pid=$(cat "$REPORT_PID_FILE")
    if kill -0 "$pid" 2>/dev/null; then kill -TERM "$pid"; wait "$pid" 2>/dev/null || true; fi
    rm -f "$REPORT_PID_FILE"
    echo "Background process cleaned up."
}
