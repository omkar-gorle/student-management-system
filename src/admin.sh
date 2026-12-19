#!/usr/bin/env bash

require_admin() {
    [[ "${CURRENT_ROLE:-}" == "admin" ]] || { echo "Unauthorized action."; return 1; }
}

admin_list_students() {
    column -s, -t < "$DATA_DIR/students.csv" 2>/dev/null || cat "$DATA_DIR/students.csv"
}

admin_add_student() {
    require_admin || return
    local name email phone id
    name=$(safe_input "Student name: ") || return
    email=$(safe_input "Email: ") || return
    phone=$(safe_input "Phone: ") || return
    [[ -n "$name" && "$email" == *@* ]] || { echo "Invalid name or email."; return 1; }
    id=$(generate_id "$DATA_DIR/students.csv" "STU")
    with_lock "$DATA_DIR/students.csv" bash -c 'printf "%s,%s,%s,%s,active\n" "$1" "$2" "$3" "$4" >> "$5"' _ "$id" "$name" "$email" "$phone" "$DATA_DIR/students.csv"
    local password="Student123!"
    local hash; hash=$(hash_password "$password")
    with_lock "$DATA_DIR/users.csv" bash -c 'printf "%s,student,%s,%s,active,0,\n" "$1" "$2" "$3" >> "$4"' _ "$id" "$id" "$hash" "$DATA_DIR/users.csv"
    echo "Student $id created. Initial username/password: $id / $password"
    log_event "ADMIN" "Created student $id"
}

admin_delete_student() {
    require_admin || return
    local id
    id=$(safe_input "Student ID to deactivate: ") || return
    confirm_action || return
    with_lock "$DATA_DIR/students.csv" bash -c '
        tmp=$(mktemp); awk -F"," -v OFS="," -v id="$1" '\''NR==1{print;next} $1==id{$5="inactive"} {print}'\'' "$2" > "$tmp" && mv "$tmp" "$2"
    ' _ "$id" "$DATA_DIR/students.csv"
    echo "Student $id deactivated."
}

admin_add_teacher() {
    require_admin || return
    local id name email dept password hash
    name=$(safe_input "Teacher name: ") || return
    email=$(safe_input "Email: ") || return
    dept=$(safe_input "Department: ") || return
    id=$(generate_id "$DATA_DIR/teachers.csv" "TCH")
    with_lock "$DATA_DIR/teachers.csv" bash -c 'printf "%s,%s,%s,%s,active\n" "$1" "$2" "$3" "$4" >> "$5"' _ "$id" "$name" "$email" "$dept" "$DATA_DIR/teachers.csv"
    password="Teacher123!"
    hash=$(hash_password "$password")
    with_lock "$DATA_DIR/users.csv" bash -c 'printf "%s,teacher,%s,%s,active,0,\n" "$1" "$2" "$3" >> "$4"' _ "$id" "$id" "$hash" "$DATA_DIR/users.csv"
    echo "Teacher $id created. Initial username/password: $id / $password"
}

admin_course_menu() {
    require_admin || return
    local id name dept teacher
    echo "1) Create course  2) Assign teacher  3) Enroll student  4) List courses  5) Create examination"
    local choice; choice=$(safe_input "Choice: ") || return
    case "$choice" in
        1)
            id=$(generate_id "$DATA_DIR/courses.csv" "CRS")
            name=$(safe_input "Course name: ") || return
            dept=$(safe_input "Department: ") || return
            with_lock "$DATA_DIR/courses.csv" bash -c 'printf "%s,%s,%s,\n" "$1" "$2" "$3" >> "$4"' _ "$id" "$name" "$dept" "$DATA_DIR/courses.csv"
            echo "Course $id created."
            ;;
        2)
            id=$(safe_input "Course ID: ") || return
            teacher=$(safe_input "Teacher ID: ") || return
            with_lock "$DATA_DIR/courses.csv" bash -c '
                tmp=$(mktemp); awk -F"," -v OFS="," -v id="$1" -v t="$2" '\''NR==1{print;next} $1==id{$4=t} {print}'\'' "$3" > "$tmp" && mv "$tmp" "$3"
            ' _ "$id" "$teacher" "$DATA_DIR/courses.csv"
            ;;
        3)
            local student course
            student=$(safe_input "Student ID: ") || return
            course=$(safe_input "Course ID: ") || return
            if awk -F',' -v s="$student" -v c="$course" '$1==s && $2==c {found=1} END{exit !found}' "$DATA_DIR/enrollments.csv"; then
                echo "Duplicate enrollment rejected."; return
            fi
            with_lock "$DATA_DIR/enrollments.csv" bash -c 'printf "%s,%s\n" "$1" "$2" >> "$3"' _ "$student" "$course" "$DATA_DIR/enrollments.csv"
            echo "Enrollment added."
            ;;
        4) column -s, -t < "$DATA_DIR/courses.csv" 2>/dev/null || cat "$DATA_DIR/courses.csv" ;;
        5)
            local exam course title max
            exam=$(generate_id "$DATA_DIR/examinations.csv" "EXM")
            course=$(safe_input "Course ID: ") || return
            title=$(safe_input "Exam title: ") || return
            max=$(safe_input "Maximum marks: ") || return
            require_number "$max" || { echo "Maximum marks must be numeric."; return 1; }
            with_lock "$DATA_DIR/examinations.csv" bash -c 'printf "%s,%s,%s,%s\n" "$1" "$2" "$3" "$4" >> "$5"' _ "$exam" "$course" "$title" "$max" "$DATA_DIR/examinations.csv"
            echo "Examination $exam created."
            ;;
        *) echo "Invalid choice." ;;
    esac
}

admin_dashboard() {
    require_admin || return
    while :; do
        clear 2>/dev/null || true
        echo "=== $APP_NAME Administrator ==="
        echo "1 Students  2 Add teacher  3 Course management"
        echo "4 Reports  5 Backup  6 Restore  7 Change password  8 Logout"
        local choice; choice=$(safe_input "Choice: ") || break
        case "$choice" in
            1) echo "1 Add  2 List  3 Deactivate"; local s; s=$(safe_input "Choice: ") || continue; [[ "$s" == "1" ]] && admin_add_student; [[ "$s" == "2" ]] && admin_list_students; [[ "$s" == "3" ]] && admin_delete_student ;;
            2) admin_add_teacher ;;
            3) admin_course_menu ;;
            4) reports_menu ;;
            5) local backup; backup=$(create_backup) && echo "Created $backup" ;;
            6) echo "Backups:"; ls -1 "$BACKUP_DIR"; local name; name=$(safe_input "Backup filename: ") || continue; restore_backup "$name" && echo "Restored." ;;
            7) local old new; old=$(secure_input "Old password: ") || continue; new=$(secure_input "New password (8+ chars): ") || continue; change_password "$old" "$new"; (( $? == 0 )) && echo "Password changed." || echo "Password change failed." ;;
            8) logout; return ;;
            *) echo "Invalid choice." ;;
        esac
        pause_menu
    done
}
