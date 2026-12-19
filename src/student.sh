#!/usr/bin/env bash
# Student workflows: own profile, courses, attendance, marks and performance.

require_student() {
    [[ "${CURRENT_ROLE:-}" == "student" ]] || { echo "Unauthorized action."; return 1; }
}

student_show_courses() {
    local out
    out=$(awk -F',' -v s="$CURRENT_USER" '
        NR==FNR { if (FNR>1) name[$1]=$2; next }
        FNR>1 && $1==s { printf "%s (%s)\n", name[$2], $2 }' "$DATA_DIR/courses.csv" "$DATA_DIR/enrollments.csv")
    if [[ -n "$out" ]]; then echo "$out"; else echo "No enrolled courses."; fi
}

student_show_marks() {
    local out
    out=$(awk -F',' -v s="$CURRENT_USER" '
        NR==FNR { if (FNR>1) { title[$1]=$3; max[$1]=$4 }; next }
        FNR>1 && $2==s { printf "%s %s: %s / %s\n", $1, title[$1], $3, max[$1] }' "$DATA_DIR/examinations.csv" "$DATA_DIR/results.csv")
    if [[ -n "$out" ]]; then echo "$out"; else echo "No marks recorded."; fi
}

student_dashboard() {
    require_student || return
    while :; do
        clear 2>/dev/null || true
        echo "=== $APP_NAME Student ==="
        echo "1 Profile  2 Enrolled courses  3 Attendance  4 Marks  5 Performance  6 Change password  7 Logout"
        local choice
        choice=$(read_line "Choice: ") || { logout; return; }
        case "$choice" in
            1) awk -F',' -v s="$CURRENT_USER" 'NR==1 || $1==s' "$DATA_DIR/students.csv" | column -s, -t ;;
            2) student_show_courses ;;
            3) awk -F',' -v s="$CURRENT_USER" 'NR==1 || $1==s' "$DATA_DIR/attendance.csv" | column -s, -t ;;
            4) student_show_marks ;;
            5) reports_student "$CURRENT_USER" ;;
            6) change_password_prompt ;;
            7) logout; return ;;
            *) echo "Invalid choice." ;;
        esac
        pause_menu || { logout; return; }
    done
}
