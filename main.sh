#!/usr/bin/env bash

set -o nounset
set -o pipefail

PROJECT_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DATA_DIR="$PROJECT_ROOT/data"
LOG_DIR="$PROJECT_ROOT/logs"
BACKUP_DIR="$PROJECT_ROOT/backups"
REPORT_DIR="$PROJECT_ROOT/reports"
CURRENT_USER=""
CURRENT_ROLE=""

source "$PROJECT_ROOT/config/app.conf"
source "$PROJECT_ROOT/src/utilities.sh"
source "$PROJECT_ROOT/src/file_manager.sh"
source "$PROJECT_ROOT/src/auth.sh"
source "$PROJECT_ROOT/src/admin.sh"
source "$PROJECT_ROOT/src/teacher.sh"
source "$PROJECT_ROOT/src/student.sh"
source "$PROJECT_ROOT/src/reports.sh"
source "$PROJECT_ROOT/src/process_manager.sh"

cleanup() {
    if [[ -n "${BACKGROUND_PID:-}" ]] && kill -0 "$BACKGROUND_PID" 2>/dev/null; then
        kill -TERM "$BACKGROUND_PID" 2>/dev/null || true
        wait "$BACKGROUND_PID" 2>/dev/null || true
    fi
    find "$PROJECT_ROOT" -type f -name '.update.*' -delete 2>/dev/null || true
}
trap 'cleanup' EXIT
trap 'echo "Interrupted."; exit 130' INT
trap 'echo "Terminated."; exit 143' TERM

logout() {
    log_event "AUTH" "Logout: $CURRENT_USER"
    printf 'Logged out.\n'
    CURRENT_USER=""
    CURRENT_ROLE=""
}

secure_setup() {
    echo "=== Initial Administrator Setup ==="
    local username password confirm hash
    while :; do
        username=$(safe_input "Administrator username: ") || exit 1
        [[ -n "$username" ]] && break
    done
    while :; do
        password=$(secure_input "Administrator password (8+ chars): ") || exit 1
        confirm=$(secure_input "Confirm password: ") || exit 1
        [[ "$password" == "$confirm" && ${#password} -ge 8 ]] && break
        echo "Passwords must match and be at least 8 characters."
    done
    hash=$(hash_password "$password")
    printf 'id,role,username,password_hash,status,failed_attempts,locked_until\n' > "$DATA_DIR/users.csv"
    printf 'admin,admin,%s,%s,active,0,\n' "$username" "$hash" >> "$DATA_DIR/users.csv"
    chmod 600 "$DATA_DIR/users.csv"
    echo "Administrator account created."
}

login_screen() {
    clear 2>/dev/null || true
    echo "================================="
    echo "  $APP_NAME v$APP_VERSION"
    echo "  Linux Student Management System"
    echo "================================="
    local username password
    username=$(safe_input "Username: ") || return 1
    password=$(secure_input "Password: ") || return 1
    authenticate "$username" "$password"
}

main() {
    init_storage
    if [[ $(($(wc -l < "$DATA_DIR/users.csv") - 1)) -eq 0 ]]; then
        secure_setup
    fi
    while :; do
        if login_screen; then
            case "$CURRENT_ROLE" in
                admin) admin_dashboard ;;
                teacher) teacher_dashboard ;;
                student) student_dashboard ;;
                *) echo "Unknown role; access denied."; logout ;;
            esac
        else
            sleep 1
        fi
    done
}

main "$@"
