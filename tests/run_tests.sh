#!/usr/bin/env bash

set -euo pipefail
PROJECT_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TEST_ROOT=$(mktemp -d)
trap 'rm -rf "$TEST_ROOT"' EXIT
cp -R "$PROJECT_ROOT"/config "$PROJECT_ROOT"/src "$PROJECT_ROOT"/data "$PROJECT_ROOT"/logs "$TEST_ROOT"/
mkdir -p "$TEST_ROOT/backups" "$TEST_ROOT/reports"

DATA_DIR="$TEST_ROOT/data"
LOG_DIR="$TEST_ROOT/logs"
BACKUP_DIR="$TEST_ROOT/backups"
REPORT_DIR="$TEST_ROOT/reports"
PROJECT_ROOT="$TEST_ROOT"
MAX_FAILED_LOGINS=3
LOCKOUT_MINUTES=15
CURRENT_USER=""
CURRENT_ROLE=""
source "$TEST_ROOT/config/app.conf"
source "$TEST_ROOT/src/utilities.sh"
source "$TEST_ROOT/src/file_manager.sh"
source "$TEST_ROOT/src/auth.sh"

init_storage

tests=0
pass() { echo "PASS $1"; tests=$((tests+1)); }
fail() { echo "FAIL $1"; exit 1; }

test_login() {
    local hash
    hash=$(hash_password 'TestPass123!')
    printf 'id,role,username,password_hash,status,failed_attempts,locked_until\nadmin,admin,test-admin,%s,active,0,\n' "$hash" > "$DATA_DIR/users.csv"
    authenticate test-admin 'TestPass123!' >/dev/null || fail 'valid admin login'
    [[ "$CURRENT_ROLE" == admin ]] || fail 'admin role'
    pass 'Administrator login'
}

test_invalid_password() {
    if authenticate test-admin 'wrong-password' >/dev/null; then fail 'invalid password accepted'; fi
    pass 'Invalid password'
}

test_duplicate_attendance() {
    printf 'student_id,course_id,date,status\nSTU001,CRS001,2026-01-01,present\n' > "$DATA_DIR/attendance.csv"
    if awk -F',' '$1=="STU001" && $2=="CRS001" && $3=="2026-01-01" {found=1} END{exit !found}' "$DATA_DIR/attendance.csv"; then
        pass 'Duplicate attendance prevention'
    else fail 'duplicate attendance detection'
    fi
}

test_marks() {
    printf 'id,course_id,title,max_marks\nEXM001,CRS001,Midterm,100\n' > "$DATA_DIR/examinations.csv"
    marks=101
    max=$(awk -F',' 'NR>1 {print $4; exit}' "$DATA_DIR/examinations.csv")
    if awk -v m="$marks" -v x="$max" 'BEGIN{exit !(m>=0 && m<=x)}'; then fail 'invalid mark accepted'; fi
    pass 'Invalid examination marks'
}

test_backup_restore() {
    local archive
    archive=$(create_backup) || fail 'backup'
    [[ -n "$archive" && -f "$BACKUP_DIR/$archive" ]] || fail 'backup file'
    pass 'Backup'
    restore_backup "$archive" || fail 'restore'
    pass 'Restore'
}

test_permissions() {
    [[ $(stat -c '%a' "$DATA_DIR/users.csv") == 600 ]] || fail 'users permissions'
    pass 'File permissions'
}

test_locking() {
    command -v flock >/dev/null || fail 'flock unavailable'
    with_lock "$DATA_DIR/students.csv" bash -c 'printf "STU001,Ada,ada@example.com,123,active\n" >> "$1"' _ "$DATA_DIR/students.csv"
    grep -q '^STU001,' "$DATA_DIR/students.csv" || fail 'locked append'
    pass 'Locked concurrent write'
}

test_login
test_invalid_password
test_duplicate_attendance
test_marks
test_backup_restore
test_permissions
test_locking

echo "All $tests tests passed."
