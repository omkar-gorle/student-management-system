#!/usr/bin/env bash

require_teacher() {
    [[ "${CURRENT_ROLE:-}" == "teacher" ]] || { echo "Unauthorized action."; return 1; }
}

teacher_courses() {
    require_teacher || return
    awk -F',' -v teacher="$CURRENT_USER" 'NR==1 || $4==teacher' "$DATA_DIR/courses.csv"
}

teacher_attendance() {
    require_teacher || return
    local course student date status
    course=$(safe_input "Course ID: ") || return
    if ! awk -F',' -v c="$course" -v t="$CURRENT_USER" 'NR>1 && $1==c && $4==t {found=1} END{exit !found}' "$DATA_DIR/courses.csv"; then
        echo "You are not assigned to this course."; return 1
    fi
    student=$(safe_input "Student ID: ") || return
    date=$(safe_input "Date (YYYY-MM-DD): ") || return
    [[ "$date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "Invalid date."; return 1; }
    status=$(safe_input "Status (present/absent/leave): ") || return
    [[ "$status" == present || "$status" == absent || "$status" == leave ]] || { echo "Invalid status."; return 1; }
    if awk -F',' -v s="$student" -v c="$course" -v d="$date" '$1==s && $2==c && $3==d {found=1} END{exit !found}' "$DATA_DIR/attendance.csv"; then
        echo "Duplicate attendance entry rejected."; return 1
    fi
    with_lock "$DATA_DIR/attendance.csv" bash -c 'printf "%s,%s,%s,%s\n" "$1" "$2" "$3" "$4" >> "$5"' _ "$student" "$course" "$date" "$status" "$DATA_DIR/attendance.csv"
    echo "Attendance recorded."
}

teacher_marks() {
    require_teacher || return
    local exam course title max student marks
    course=$(safe_input "Course ID: ") || return
    exam=$(safe_input "Exam ID: ") || return
    student=$(safe_input "Student ID: ") || return
    marks=$(safe_input "Marks: ") || return
    require_number "$marks" || { echo "Marks must be numeric."; return 1; }
    max=$(awk -F',' -v e="$exam" 'NR>1 && $1==e {print $4; exit}' "$DATA_DIR/examinations.csv")
    [[ -n "$max" ]] || { echo "Exam not found."; return 1; }
    awk -v m="$marks" -v x="$max" 'BEGIN{exit !(m>=0 && m<=x)}' || { echo "Marks exceed maximum."; return 1; }
    if awk -F',' -v e="$exam" -v s="$student" '$1==e && $2==s {found=1} END{exit !found}' "$DATA_DIR/results.csv"; then
        local tmp; tmp=$(mktemp)
        awk -F',' -v OFS="," -v e="$exam" -v s="$student" -v m="$marks" 'NR==1{print;next} $1==e && $2==s{$3=m} {print}' "$DATA_DIR/results.csv" > "$tmp"
        mv "$tmp" "$DATA_DIR/results.csv"
    else
        with_lock "$DATA_DIR/results.csv" bash -c 'printf "%s,%s,%s\n" "$1" "$2" "$3" >> "$4"' _ "$exam" "$student" "$marks" "$DATA_DIR/results.csv"
    fi
    echo "Marks saved."
}

teacher_dashboard() {
    require_teacher || return
    while :; do
        clear 2>/dev/null || true
        echo "=== $APP_NAME Teacher ==="
        echo "1 Assigned courses  2 Mark attendance  3 Enter marks"
        echo "4 View reports  5 Change password  6 Logout"
        local choice; choice=$(safe_input "Choice: ") || break
        case "$choice" in
            1) teacher_courses ;;
            2) teacher_attendance ;;
            3) teacher_marks ;;
            4) reports_menu ;;
            5) local old new; old=$(secure_input "Old password: ") || continue; new=$(secure_input "New password (8+ chars): ") || continue; change_password "$old" "$new"; (( $? == 0 )) && echo "Password changed." || echo "Failed." ;;
            6) logout; return ;;
            *) echo "Invalid choice." ;;
        esac
        pause_menu
    done
}
