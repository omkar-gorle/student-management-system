#!/usr/bin/env bash
# Teacher workflows: assigned courses, attendance and marks.

require_teacher() {
    [[ "${CURRENT_ROLE:-}" == "teacher" ]] || { echo "Unauthorized action."; return 1; }
}

teacher_courses() {
    require_teacher || return
    awk -F',' -v teacher="$CURRENT_USER" 'NR==1 || $4==teacher' "$DATA_DIR/courses.csv" | column -s, -t
}

teacher_assigned_to() {
    awk -F',' -v c="$1" -v t="$CURRENT_USER" 'NR>1 && $1==c && $4==t {found=1} END{exit !found}' "$DATA_DIR/courses.csv"
}

# Adds an attendance row unless one exists for the same student, course and date.
# Call it under with_lock on attendance.csv.
_record_attendance() {
    local s="$1" c="$2" d="$3" st="$4"
    if awk -F',' -v s="$s" -v c="$c" -v d="$d" 'NR>1 && $1==s && $2==c && $3==d {found=1} END{exit !found}' "$DATA_DIR/attendance.csv"; then
        return 3
    fi
    printf '%s,%s,%s,%s\n' "$s" "$c" "$d" "$st" >> "$DATA_DIR/attendance.csv"
}

teacher_attendance() {
    require_teacher || return
    local course student date status rc
    course=$(safe_input "Course ID: ") || return
    teacher_assigned_to "$course" || { echo "You are not assigned to this course."; return 1; }
    student=$(safe_input "Student ID: ") || return
    is_enrolled "$student" "$course" || { echo "Student is not enrolled in this course."; return 1; }
    date=$(safe_input "Date (YYYY-MM-DD): ") || return
    if ! [[ "$date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! date -d "$date" >/dev/null 2>&1; then
        echo "Invalid date."; return 1
    fi
    status=$(safe_input "Status (present/absent/leave): ") || return
    [[ "$status" == present || "$status" == absent || "$status" == leave ]] || { echo "Invalid status."; return 1; }
    with_lock "$DATA_DIR/attendance.csv" _record_attendance "$student" "$course" "$date" "$status"
    rc=$?
    case "$rc" in
        0) echo "Attendance recorded." ;;
        3) echo "Duplicate attendance entry rejected." ;;
        *) echo "Could not record attendance."; return 1 ;;
    esac
}

# Replaces the mark for an exam and student, or adds it if none exists. Call it under with_lock.
_record_marks() {
    local e="$1" s="$2" m="$3" tmp
    tmp=$(mktemp "$DATA_DIR/.update.XXXXXX") || return 1
    awk -F',' -v OFS=',' -v e="$e" -v s="$s" -v m="$m" '
        NR==1 {print; next}
        $1==e && $2==s { print e, s, m; done=1; next }
        {print}
        END { if (!done) print e, s, m }' "$DATA_DIR/results.csv" > "$tmp" && mv -f "$tmp" "$DATA_DIR/results.csv" || { rm -f "$tmp"; return 1; }
}

teacher_marks() {
    require_teacher || return
    local course exam student marks max
    course=$(safe_input "Course ID: ") || return
    teacher_assigned_to "$course" || { echo "You are not assigned to this course."; return 1; }
    exam=$(safe_input "Exam ID: ") || return
    max=$(awk -F',' -v e="$exam" -v c="$course" 'NR>1 && $1==e && $2==c {print $4; exit}' "$DATA_DIR/examinations.csv")
    [[ -n "$max" ]] || { echo "Exam not found for this course."; return 1; }
    student=$(safe_input "Student ID: ") || return
    is_enrolled "$student" "$course" || { echo "Student is not enrolled in this course."; return 1; }
    marks=$(safe_input "Marks: ") || return
    require_number "$marks" || { echo "Marks must be numeric."; return 1; }
    awk -v m="$marks" -v x="$max" 'BEGIN{exit !(m>=0 && m<=x)}' || { echo "Marks must be between 0 and $max."; return 1; }
    with_lock "$DATA_DIR/results.csv" _record_marks "$exam" "$student" "$marks" || { echo "Could not save marks."; return 1; }
    echo "Marks saved."
}

teacher_dashboard() {
    require_teacher || return
    while :; do
        clear 2>/dev/null || true
        echo "=== $APP_NAME Teacher ==="
        echo "1 Assigned courses  2 Mark attendance  3 Enter marks"
        echo "4 View reports  5 Change password  6 Logout"
        local choice
        choice=$(read_line "Choice: ") || { logout; return; }
        case "$choice" in
            1) teacher_courses ;;
            2) teacher_attendance ;;
            3) teacher_marks ;;
            4) reports_menu ;;
            5) change_password_prompt ;;
            6) logout; return ;;
            *) echo "Invalid choice." ;;
        esac
        pause_menu || { logout; return; }
    done
}
