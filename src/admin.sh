#!/usr/bin/env bash
# Administrator workflows: people, courses, enrolment, examinations, backups.

require_admin() {
    [[ "${CURRENT_ROLE:-}" == "admin" ]] || { echo "Unauthorized action."; return 1; }
}

valid_email() {
    local re='^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'
    [[ "$1" =~ $re ]]
}

# Adds a login account. Call it under with_lock on users.csv.
_append_login() {
    printf '%s,%s,%s,%s,active,0,\n' "$1" "$2" "$1" "$3" >> "$DATA_DIR/users.csv"
}

admin_list_students() {
    column -s, -t < "$DATA_DIR/students.csv" 2>/dev/null || cat "$DATA_DIR/students.csv"
}

admin_add_student() {
    require_admin || return
    local name email phone id hash
    name=$(safe_input "Student name: ") || return
    email=$(safe_input "Email: ") || return
    phone=$(safe_input "Phone: ") || return
    if [[ -z "$name" ]] || ! valid_email "$email"; then
        echo "A name and a valid email are required."; return 1
    fi
    id=$(with_lock "$DATA_DIR/students.csv" append_row_with_id "$DATA_DIR/students.csv" STU "$name" "$email" "$phone" active) || return 1
    hash=$(hash_password "$(default_password_for student)") || return 1
    with_lock "$DATA_DIR/users.csv" _append_login "$id" student "$hash"
    echo "Student $id created. Initial login: $id / $(default_password_for student)"
    echo "The student must change this password at first login."
    log_event "ADMIN" "Created student $id"
}

# Deactivates the student record and the login account, so the student can no longer sign in.
admin_deactivate_student() {
    require_admin || return
    local id
    id=$(safe_input "Student ID to deactivate: ") || return
    if ! csv_exists "$DATA_DIR/students.csv" 1 "$id"; then
        echo "Student not found."; return 1
    fi
    confirm_action || { echo "Cancelled."; return 0; }
    with_lock "$DATA_DIR/students.csv" set_csv_field "$DATA_DIR/students.csv" 1 "$id" 5 inactive
    with_lock "$DATA_DIR/users.csv" set_csv_field "$DATA_DIR/users.csv" 3 "$id" 5 inactive
    echo "Student $id deactivated. Their login is disabled."
    log_event "ADMIN" "Deactivated student $id"
}

admin_add_teacher() {
    require_admin || return
    local name email dept id hash
    name=$(safe_input "Teacher name: ") || return
    email=$(safe_input "Email: ") || return
    dept=$(safe_input "Department: ") || return
    if [[ -z "$name" ]] || ! valid_email "$email"; then
        echo "A name and a valid email are required."; return 1
    fi
    id=$(with_lock "$DATA_DIR/teachers.csv" append_row_with_id "$DATA_DIR/teachers.csv" TCH "$name" "$email" "$dept" active) || return 1
    hash=$(hash_password "$(default_password_for teacher)") || return 1
    with_lock "$DATA_DIR/users.csv" _append_login "$id" teacher "$hash"
    echo "Teacher $id created. Initial login: $id / $(default_password_for teacher)"
    echo "The teacher must change this password at first login."
    log_event "ADMIN" "Created teacher $id"
}

# Adds an enrolment unless it already exists. Call it under with_lock on enrollments.csv.
_enroll() {
    if awk -F',' -v s="$1" -v c="$2" 'NR>1 && $1==s && $2==c {found=1} END{exit !found}' "$DATA_DIR/enrollments.csv"; then
        return 3
    fi
    printf '%s,%s\n' "$1" "$2" >> "$DATA_DIR/enrollments.csv"
}

admin_course_menu() {
    require_admin || return
    echo "1) Create course  2) Assign teacher  3) Enroll student  4) List courses  5) Create examination"
    local choice id name dept teacher student course title max rc
    choice=$(read_line "Choice: ") || return
    case "$choice" in
        1)
            name=$(safe_input "Course name: ") || return
            dept=$(safe_input "Department: ") || return
            [[ -n "$name" ]] || { echo "Course name is required."; return 1; }
            id=$(with_lock "$DATA_DIR/courses.csv" append_row_with_id "$DATA_DIR/courses.csv" CRS "$name" "$dept" "") || return 1
            echo "Course $id created."
            ;;
        2)
            id=$(safe_input "Course ID: ") || return
            csv_exists "$DATA_DIR/courses.csv" 1 "$id" || { echo "Course not found."; return 1; }
            teacher=$(safe_input "Teacher ID: ") || return
            active_exists "$DATA_DIR/teachers.csv" 1 "$teacher" || { echo "Active teacher not found."; return 1; }
            with_lock "$DATA_DIR/courses.csv" set_csv_field "$DATA_DIR/courses.csv" 1 "$id" 4 "$teacher"
            echo "Teacher $teacher assigned to $id."
            ;;
        3)
            student=$(safe_input "Student ID: ") || return
            course=$(safe_input "Course ID: ") || return
            active_exists "$DATA_DIR/students.csv" 1 "$student" || { echo "Active student not found."; return 1; }
            csv_exists "$DATA_DIR/courses.csv" 1 "$course" || { echo "Course not found."; return 1; }
            with_lock "$DATA_DIR/enrollments.csv" _enroll "$student" "$course"
            rc=$?
            case "$rc" in
                0) echo "Enrollment added." ;;
                3) echo "Duplicate enrollment rejected." ;;
                *) echo "Could not add enrollment."; return 1 ;;
            esac
            ;;
        4) column -s, -t < "$DATA_DIR/courses.csv" 2>/dev/null || cat "$DATA_DIR/courses.csv" ;;
        5)
            course=$(safe_input "Course ID: ") || return
            csv_exists "$DATA_DIR/courses.csv" 1 "$course" || { echo "Course not found."; return 1; }
            title=$(safe_input "Exam title: ") || return
            max=$(safe_input "Maximum marks: ") || return
            [[ -n "$title" ]] || { echo "Exam title is required."; return 1; }
            require_number "$max" && awk -v m="$max" 'BEGIN{exit !(m>0)}' || { echo "Maximum marks must be a positive number."; return 1; }
            id=$(with_lock "$DATA_DIR/examinations.csv" append_row_with_id "$DATA_DIR/examinations.csv" EXM "$course" "$title" "$max") || return 1
            echo "Examination $id created."
            ;;
        *) echo "Invalid choice." ;;
    esac
}

admin_students_menu() {
    echo "1 Add  2 List  3 Deactivate"
    local s
    s=$(read_line "Choice: ") || return
    case "$s" in
        1) admin_add_student ;;
        2) admin_list_students ;;
        3) admin_deactivate_student ;;
        *) echo "Invalid choice." ;;
    esac
}

admin_backup() {
    local name
    if name=$(create_backup); then
        echo "Created backup: $name"
    else
        echo "Backup failed. See logs/error.log."
    fi
}

admin_restore() {
    local name
    echo "Backups:"
    if ! ls -1 "$BACKUP_DIR"/*.tar.gz >/dev/null 2>&1; then
        echo "  (none)"; return 0
    fi
    for f in "$BACKUP_DIR"/*.tar.gz; do basename "$f"; done
    name=$(safe_input "Backup filename: ") || return
    confirm_action || { echo "Cancelled."; return 0; }
    if restore_backup "$name"; then
        echo "Restored. A safety copy of the previous data was saved in the backups folder."
        log_event "ADMIN" "Restored backup $name"
    else
        echo "Restore failed: the file is missing or is not a valid UniManage backup."
    fi
}

admin_dashboard() {
    require_admin || return
    while :; do
        clear 2>/dev/null || true
        echo "=== $APP_NAME Administrator ==="
        echo "1 Students  2 Add teacher  3 Course management"
        echo "4 Reports  5 Backup  6 Restore  7 Change password  8 Logout"
        local choice
        choice=$(read_line "Choice: ") || { logout; return; }
        case "$choice" in
            1) admin_students_menu ;;
            2) admin_add_teacher ;;
            3) admin_course_menu ;;
            4) reports_menu ;;
            5) admin_backup ;;
            6) admin_restore ;;
            7) change_password_prompt ;;
            8) logout; return ;;
            *) echo "Invalid choice." ;;
        esac
        pause_menu || { logout; return; }
    done
}
