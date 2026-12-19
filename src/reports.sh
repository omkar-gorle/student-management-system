#!/usr/bin/env bash
# Reports: academic summary, per-student report, CSV export.

count_rows() {
    awk 'NR>1 && NF {n++} END {print n+0}' "$1"
}

generate_report() {
    local out stamp
    stamp=$(date '+%Y%m%d_%H%M%S')
    out="$REPORT_DIR/report_$stamp.txt"
    {
        echo "UniManage OS Academic Report"
        echo "Generated: $(date '+%F %T')"
        echo
        echo "Students: $(count_rows "$DATA_DIR/students.csv")"
        echo "Teachers: $(count_rows "$DATA_DIR/teachers.csv")"
        echo "Courses: $(count_rows "$DATA_DIR/courses.csv")"
        echo
        echo "Attendance summary (course, student, % present):"
        awk -F',' 'NR>1 {total[$2","$1]++; if($4=="present") present[$2","$1]++}
            END {for(k in total) printf "%s,%.2f%%\n", k, 100*present[k]/total[k]}' "$DATA_DIR/attendance.csv" | sort
        echo
        echo "Average marks (student, average):"
        awk -F',' 'NR>1 && NF {sum[$2]+=$3; count[$2]++}
            END {for(s in sum) printf "%s,%.2f\n", s, sum[s]/count[s]}' "$DATA_DIR/results.csv" | sort
    } > "$out"
    chmod 600 "$out"
    printf '%s' "$out"
}

reports_student() {
    local student="$1"
    echo "Student performance for $student"
    awk -F',' -v s="$student" 'NR>1 && $2==s {sum+=$3; count++} END {if(count) printf "Average marks: %.2f\n",sum/count; else print "No marks recorded."}' "$DATA_DIR/results.csv"
    awk -F',' -v s="$student" 'NR>1 && $1==s {total++; if($4=="present") present++} END {if(total) printf "Attendance: %.2f%%\n",100*present/total; else print "No attendance recorded."}' "$DATA_DIR/attendance.csv"
}

# Student list export contains personal details, so only administrators may run it.
export_students_csv() {
    require_admin || return
    local out stamp
    stamp=$(date '+%Y%m%d_%H%M%S')
    out="$REPORT_DIR/students_$stamp.csv"
    grep -v '^$' "$DATA_DIR/students.csv" > "$out"
    chmod 600 "$out"
    echo "Exported to $out"
}

reports_menu() {
    echo "1 Generate summary  2 Student academic report  3 Export student CSV (admin)"
    echo "4 Start background report (admin)  5 Background report status  6 Stop background report"
    local choice report student
    choice=$(read_line "Choice: ") || return
    case "$choice" in
        1) report=$(generate_report) && echo "Report: $report" ;;
        2) student=$(safe_input "Student ID: ") || return; reports_student "$student" ;;
        3) export_students_csv ;;
        4) require_admin && start_background_report ;;
        5) background_status ;;
        6) stop_background_report ;;
        *) echo "Invalid choice." ;;
    esac
}
