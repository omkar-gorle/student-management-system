#!/usr/bin/env bash
# shellcheck disable=SC2034  # variables are read by the application scripts this file sources
# Tests for UniManage OS. They run the real scripts against a throwaway copy of the project,
# so the repository's own data and logs are never touched.

set -o pipefail

SRC_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TEST_ROOT=$(mktemp -d)
trap 'rm -rf "$TEST_ROOT"' EXIT

cp -R "$SRC_ROOT/main.sh" "$SRC_ROOT/config" "$SRC_ROOT/src" "$SRC_ROOT/logs" "$TEST_ROOT/"
mkdir -p "$TEST_ROOT/data" "$TEST_ROOT/backups" "$TEST_ROOT/reports"

# Same variables main.sh sets, pointing at the sandbox.
PROJECT_ROOT="$TEST_ROOT"
DATA_DIR="$TEST_ROOT/data"
LOG_DIR="$TEST_ROOT/logs"
BACKUP_DIR="$TEST_ROOT/backups"
REPORT_DIR="$TEST_ROOT/reports"
CURRENT_USER=""
CURRENT_ROLE=""
source "$TEST_ROOT/config/app.conf"
# shellcheck source=/dev/null
for f in utilities file_manager auth admin teacher student reports process_manager; do
    source "$TEST_ROOT/src/$f.sh"
done
init_storage

pass=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
die() { echo "FAIL $1"; exit 1; }
check() { local desc="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$desc"; else die "$desc"; fi; }
check_not() { local desc="$1"; shift; if "$@" >/dev/null 2>&1; then die "$desc"; else ok "$desc"; fi; }
contains() { [[ "$1" == *"$2"* ]]; }
equals() { [[ "$1" == "$2" ]]; }
differs() { [[ "$1" != "$2" ]]; }
# shellcheck disable=SC2053  # the second argument is a glob pattern on purpose
matches() { [[ "$1" == $2 ]]; }
mode_is() { [[ "$(stat -c '%a' "$1")" == "$2" ]]; }
# Runs a login in a subshell so the test's own CURRENT_USER and CURRENT_ROLE are not changed.
try_login() { ( authenticate "$1" "$2" >/dev/null 2>&1 ); }
pipe_safe_input() { printf '%s\n' "$1" | safe_input "" >/dev/null 2>&1; }

echo "--- End to end (main.sh driven by piped input)"
out=$(printf 'admin\nsecret123\nsecret123\n' | timeout 20 bash "$TEST_ROOT/main.sh" 2>&1)
contains "$out" "Administrator account created" && ok "first run creates the administrator" || die "first run creates the administrator"
contains "$out" "Administrator username:" && ok "setup prompts are visible" || die "setup prompts are visible"
check "stored username is exactly what was typed" awk -F',' 'NR==2 && $1=="admin" && $3=="admin" {f=1} END{exit !f}' "$DATA_DIR/users.csv"
out=$(printf 'admin\nsecret123\n8\n' | timeout 20 bash "$TEST_ROOT/main.sh" 2>&1)
contains "$out" "Logged out." && ok "administrator can log in and log out" || die "administrator can log in and log out"
out=$(printf 'admin\nwrongpass\n' | timeout 20 bash "$TEST_ROOT/main.sh" 2>&1)
contains "$out" "Invalid username or password." && ok "wrong password is rejected end to end" || die "wrong password is rejected end to end"
check "Ctrl-D at the login prompt exits instead of looping" timeout 20 bash "$TEST_ROOT/main.sh" </dev/null

echo "--- Password hashing"
h1=$(hash_password 'Pass,word!:1')
h2=$(hash_password 'Pass,word!:1')
check "new hashes use the PBKDF2 format" matches "$h1" 'pbkdf2$*'
check "the same password gets a different salt each time" differs "$h1" "$h2"
check "correct password verifies" verify_password "$h1" 'Pass,word!:1'
check_not "wrong password does not verify" verify_password "$h1" 'wrong'
legacy=$(printf '%s' 'OldPass1' | sha256sum | awk '{print $1}')
check "legacy SHA-256 hash still verifies" verify_password "$legacy" 'OldPass1'
check "commas are accepted in passwords" equals "$(printf 'a,b,c\n' | secure_input '' 2>/dev/null)" 'a,b,c'
check "safe_input trims whitespace" equals "$(printf '  Ada  \n' | safe_input '' 2>/dev/null)" 'Ada'
check_not "safe_input rejects commas" pipe_safe_input 'a,b'
check "safe_input accepts plain text" pipe_safe_input 'ab'
check_not "menu reader returns failure at end of input" read_line "" </dev/null

echo "--- Login, lockout and legacy upgrade"
check "administrator login works" authenticate admin secret123
equals "$CURRENT_ROLE" admin && ok "login sets the role" || die "login sets the role"
with_lock "$DATA_DIR/users.csv" update_user_record admin "" 0 ""
check_not "failed login 1" authenticate admin nope
check_not "failed login 2" authenticate admin nope
check_not "failed login 3 locks the account" authenticate admin nope
check_not "correct password refused while locked" try_login admin secret123
with_lock "$DATA_DIR/users.csv" update_user_record admin "" 0 "$(( $(date +%s) - 5 ))"
check "login works again after the lock expires" try_login admin secret123
with_lock "$DATA_DIR/users.csv" update_user_record admin "" 0 ""
check_not "one failure after expiry does not re-lock the account" try_login admin nope
check "account is still usable after one failure" try_login admin secret123
printf 'LEG001,student,legacy1,%s,active,0,\n' "$legacy" >> "$DATA_DIR/users.csv"
check "legacy account logs in" try_login legacy1 OldPass1
check "legacy hash is upgraded on login" matches "$(get_user_field legacy1 4)" 'pbkdf2$*'

echo "--- Students, teachers and courses"
CURRENT_USER="admin"; CURRENT_ROLE="admin"
out=$(printf 'Ada Lovelace\nada@example.com\n5550100\n' | admin_add_student)
contains "$out" "Student STU001 created" && ok "administrator adds a student" || die "administrator adds a student"
out=$(printf 'Bad\nnot-an-email\n\n' | admin_add_student)
contains "$out" "valid email" && ok "invalid email is rejected" || die "invalid email is rejected"
out=$( (CURRENT_ROLE=student; printf 'x\n' | admin_add_student) 2>&1)
contains "$out" "Unauthorized" && ok "non-administrators cannot add students" || die "non-administrators cannot add students"
check "new student can log in with the initial password" try_login STU001 'Student123!'
out=$(printf 'Alan Turing\nalan@example.com\n\n' | admin_add_student)
contains "$out" "STU002" && ok "second student gets the next ID" || die "second student gets the next ID"
out=$(printf 'STU001\ny\n' | admin_deactivate_student)
contains "$out" "deactivated" && ok "student is deactivated" || die "student is deactivated"
check_not "deactivated student cannot log in" try_login STU001 'Student123!'
out=$(printf 'Grace Hopper\ngrace@example.com\nComputer Science\n' | admin_add_teacher)
contains "$out" "Teacher TCH001 created" && ok "administrator adds a teacher" || die "administrator adds a teacher"
out=$(printf '1\nDatabases\nComputer Science\n' | admin_course_menu)
contains "$out" "CRS001 created" && ok "course is created" || die "course is created"
out=$(printf '1\nNetworks\nComputer Science\n' | admin_course_menu)
contains "$out" "CRS002 created" && ok "second course is created" || die "second course is created"
out=$(printf '2\nCRS001\nTCH001\n' | admin_course_menu)
contains "$out" "assigned" && ok "teacher is assigned to a course" || die "teacher is assigned to a course"
out=$(printf '2\nCRS001\nTCH999\n' | admin_course_menu)
contains "$out" "Active teacher not found" && ok "assigning an unknown teacher is rejected" || die "assigning an unknown teacher is rejected"
out=$(printf '3\nSTU002\nCRS001\n' | admin_course_menu)
contains "$out" "Enrollment added." && ok "student is enrolled" || die "student is enrolled"
out=$(printf '3\nSTU002\nCRS001\n' | admin_course_menu)
contains "$out" "Duplicate enrollment rejected." && ok "duplicate enrollment is rejected" || die "duplicate enrollment is rejected"
out=$(printf '3\nSTU001\nCRS001\n' | admin_course_menu)
contains "$out" "Active student not found" && ok "deactivated student cannot be enrolled" || die "deactivated student cannot be enrolled"
out=$(printf '5\nCRS001\nMidterm\n100\n' | admin_course_menu)
contains "$out" "EXM001 created" && ok "examination is created" || die "examination is created"

echo "--- Teacher workflows"
CURRENT_USER="TCH001"; CURRENT_ROLE="teacher"
check "teacher logs in with the initial password" try_login TCH001 'Teacher123!'
out=$(printf 'CRS001\nSTU002\n2026-01-01\npresent\n' | teacher_attendance)
contains "$out" "Attendance recorded." && ok "attendance is recorded" || die "attendance is recorded"
out=$(printf 'CRS001\nSTU002\n2026-01-01\npresent\n' | teacher_attendance)
contains "$out" "Duplicate attendance entry rejected." && ok "duplicate attendance is rejected" || die "duplicate attendance is rejected"
out=$(printf 'CRS002\n' | teacher_attendance)
contains "$out" "not assigned" && ok "attendance for an unassigned course is refused" || die "attendance for an unassigned course is refused"
out=$(printf 'CRS001\nSTU001\n2026-01-02\nabsent\n' | teacher_attendance)
contains "$out" "not enrolled" && ok "attendance for a non-enrolled student is refused" || die "attendance for a non-enrolled student is refused"
out=$(printf 'CRS001\nSTU002\n2026-13-45\n' | teacher_attendance)
contains "$out" "Invalid date." && ok "impossible date is rejected" || die "impossible date is rejected"
out=$(printf 'CRS001\nEXM001\nSTU002\n101\n' | teacher_marks)
contains "$out" "between 0 and 100" && ok "marks above the maximum are rejected" || die "marks above the maximum are rejected"
out=$(printf 'CRS001\nEXM001\nSTU002\n85\n' | teacher_marks)
contains "$out" "Marks saved." && ok "marks are saved" || die "marks are saved"
out=$(printf 'CRS001\nEXM001\nSTU002\n90\n' | teacher_marks)
contains "$out" "Marks saved." && ok "marks can be corrected" || die "marks can be corrected"
rows=$(awk -F',' '$1=="EXM001" && $2=="STU002"' "$DATA_DIR/results.csv" | wc -l)
equals "$rows" 1 && ok "correcting marks replaces the row instead of duplicating it" || die "correcting marks replaces the row instead of duplicating it"
check "corrected value is stored" grep -q '^EXM001,STU002,90$' "$DATA_DIR/results.csv"
out=$(printf 'CRS002\nEXM001\nSTU002\n50\n' | teacher_marks)
contains "$out" "not assigned" && ok "marks for an unassigned course are refused" || die "marks for an unassigned course are refused"
out=$(CURRENT_ROLE=student; printf 'x\n' | export_students_csv 2>&1)
contains "$out" "Unauthorized" && ok "teachers cannot export the student list" || die "teachers cannot export the student list"

echo "--- Reports, backups and restore"
CURRENT_USER="admin"; CURRENT_ROLE="admin"
out=$(generate_report)
check "summary report is written" test -f "$out"
check "report file is private" mode_is "$out" 600
name=$(create_backup)
check "backup is created" test -f "$BACKUP_DIR/$name"
check "restore from a valid backup succeeds" restore_backup "$name"
tar -czf "$BACKUP_DIR/evil.tar.gz" -C "$TEST_ROOT" --transform='s,^config/app.conf,../escape.txt,' config/app.conf
check_not "restore refuses a path that escapes the project" restore_backup evil.tar.gz
check_not "refused restore wrote nothing outside the project" test -e "$TEST_ROOT/../escape.txt"
tar -czf "$BACKUP_DIR/other.tar.gz" -C "$TEST_ROOT" --transform='s,^config/app.conf,etc/other.conf,' config/app.conf
check_not "restore refuses entries outside data, logs and config" restore_backup other.tar.gz
check_not "restore refuses names with a directory part" restore_backup "../$name"

echo "--- Storage and configuration"
check "user file is private" mode_is "$DATA_DIR/users.csv" 600
check_not "report folder is not overridden by app.conf" grep -q '^REPORT_DIR' "$SRC_ROOT/config/app.conf"
append_probe() { printf '%s\n' "$1" >> "$2"; }
probe="$DATA_DIR/probe.csv"
: > "$probe"
for i in $(seq 1 30); do with_lock "$probe" append_probe "row$i" "$probe" & done
wait
equals "$(wc -l < "$probe")" 30 && ok "30 concurrent locked writes are all kept" || die "30 concurrent locked writes are all kept"

echo
echo "All $pass tests passed."
