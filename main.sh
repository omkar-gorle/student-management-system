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
    if [[ -f "$(report_pid_file)" ]]; then
        stop_background_report >/dev/null 2>&1 || true
    fi
    find "$DATA_DIR" -maxdepth 1 -type f -name '.update.*' -delete 2>/dev/null || true
}
trap 'cleanup' EXIT
trap 'echo; echo "Interrupted."; exit 130' INT
trap 'echo; echo "Terminated."; exit 143' TERM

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
        username=$(read_line "Administrator username: ") || exit 0
        if [[ -z "$username" || "$username" == *,* ]]; then
            echo "Username is required and may not contain commas."
            continue
        fi
        break
    done
    while :; do
        password=$(secure_input "Administrator password (8+ chars): ") || exit 0
        confirm=$(secure_input "Confirm password: ") || exit 0
        [[ "$password" == "$confirm" && ${#password} -ge 8 ]] && break
        echo "Passwords must match and be at least 8 characters."
    done
    hash=$(hash_password "$password") || { echo "Could not hash the password. Is openssl installed?"; exit 1; }
    printf 'id,role,username,password_hash,status,failed_attempts,locked_until\n' > "$DATA_DIR/users.csv"
    printf 'admin,admin,%s,%s,active,0,\n' "$username" "$hash" >> "$DATA_DIR/users.csv"
    chmod 600 "$DATA_DIR/users.csv"
    log_event "ADMIN" "Administrator account created: $username"
    echo "Administrator account created. Please log in."
}

# Returns 0 on success, 1 on a failed attempt, 2 when input ends.
login_screen() {
    clear 2>/dev/null || true
    echo "================================="
    echo "  $APP_NAME v$APP_VERSION"
    echo "  Linux Student Management System"
    echo "================================="
    local username password
    username=$(read_line "Username: ") || return 2
    password=$(secure_input "Password: ") || return 2
    authenticate "$username" "$password"
}

dispatch_role() {
    require_password_change_if_default
    case "$CURRENT_ROLE" in
        admin) admin_dashboard ;;
        teacher) teacher_dashboard ;;
        student) student_dashboard ;;
        *) echo "Unknown role; access denied."; logout ;;
    esac
}

main() {
    if ! command -v openssl >/dev/null 2>&1; then
        echo "UniManage OS needs openssl for password hashing. Install it with: sudo apt install openssl" >&2
        exit 1
    fi
    init_storage
    if (( $(wc -l < "$DATA_DIR/users.csv") <= 1 )); then
        secure_setup
    fi
    while :; do
        login_screen
        case $? in
            0) dispatch_role ;;
            2) echo; exit 0 ;;
            *) sleep 1 ;;
        esac
    done
}

main "$@"
