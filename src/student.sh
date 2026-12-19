#!/usr/bin/env bash

require_student() {
    [[ "${CURRENT_ROLE:-}" == "student" ]] || { echo "Unauthorized action."; return 1; }
}

student_dashboard() {
    require_student || return
    while :; do
        clear 2>/dev/null || true
        echo "=== $APP_NAME Student ==="
        echo "1 Profile  2 Enrolled courses  3 Attendance  4 Marks  5 Performance  6 Change password  7 Logout"
        local choice; choice=$(safe_input "Choice: ") || break
        case "$choice" in
            1) awk -F',' -v s="$CURRENT_USER" 'NR==1 || $1==s' "$DATA_DIR/students.csv" ;;
            2) awk -F',' -v s="$CURRENT_USER" 'NR==FNR {courses[$1]=$2; next} $1==s {print "Course:",courses[$2],"(ID:",$2")"}' "$DATA_DIR/courses.csv" "$DATA_DIR/enrollments.csv" ;;
            3) awk -F',' -v s="$CURRENT_USER" 'NR==1 || $1==s' "$DATA_DIR/attendance.csv" ;;
            4) awk -F',' -v s="$CURRENT_USER" 'NR>1 && $2==s {print "Exam "$1": "$3" marks"}' "$DATA_DIR/results.csv" ;;
            5) reports_student "$CURRENT_USER" ;;
            6) local old new; old=$(secure_input "Old password: ") || continue; new=$(secure_input "New password (8+ chars): ") || continue; change_password "$old" "$new"; (( $? == 0 )) && echo "Password changed." || echo "Failed." ;;
            7) logout; return ;;
            *) echo "Invalid choice." ;;
        esac
        pause_menu
    done
}
