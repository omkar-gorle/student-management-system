#!/usr/bin/env bash
# Background report process: started with &, tracked by a PID file.

report_pid_file() {
    printf '%s' "$REPORT_DIR/background.pid"
}

start_background_report() {
    local pidfile pid
    pidfile=$(report_pid_file)
    if [[ -f "$pidfile" ]]; then
        pid=$(cat "$pidfile")
        if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
            echo "A background report is already running (PID $pid)."
            return 1
        fi
    fi
    (sleep 2; generate_report >> "$LOG_DIR/application.log" 2>>"$LOG_DIR/error.log") &
    pid=$!
    printf '%s\n' "$pid" > "$pidfile"
    echo "Started background report process PID $pid."
}

background_status() {
    local pidfile pid
    pidfile=$(report_pid_file)
    [[ -f "$pidfile" ]] || { echo "No background report has been started."; return 0; }
    pid=$(cat "$pidfile")
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
        ps -p "$pid" -o pid=,stat=,cmd=
    else
        echo "Background report (PID $pid) has finished."
    fi
}

stop_background_report() {
    local pidfile pid
    pidfile=$(report_pid_file)
    [[ -f "$pidfile" ]] || { echo "No background report has been started."; return 0; }
    pid=$(cat "$pidfile")
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
        kill -TERM "$pid" 2>/dev/null
        wait "$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile"
    echo "Background report stopped."
}
