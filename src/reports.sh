#!/usr/bin/env bash

generate_report() {
    local out="$REPORT_DIR/report_$(date '+%Y%m%d_%H%M%S').txt"
    {
        echo "UniManage OS Academic Report"
        echo "Generated: $(date '+%F %T')"
        echo
        echo "Students: $(($(wc -l < "$DATA_DIR/students.csv") - 1))"
        echo "Teachers: $(($(wc -l < "$DATA_DIR/teachers.csv") - 1))"
        echo "Courses: $(($(wc -l < "$DATA_DIR/courses.csv") - 1))"
        echo
        echo "Attendance summary:"
        awk -F',' 'NR>1 {total[$1","$2]++; if($4=="present") present[$1","$2]++} END {for(k in total) {split(k,a,","); printf "%s,%s,%.2f%%\n",a[1],a[2],100*present[k]/total[k]}}' "$DATA_DIR/attendance.csv" | sort
        echo
        echo "Result summary:"
        awk -F',' 'NR>1 {sum[$2]+=$3; count[$2]++} END {for(s in sum) printf "%s,average=%.2f\n",s,sum[s]/count[s]}' "$DATA_DIR/results.csv" | sort
    } > "$out"
    echo "$out"
}

reports_student() {
    local student="$1"
    echo "Student performance for $student"
    awk -F',' -v s="$student" 'NR>1 && $2==s {sum+=$3; count++} END {if(count) printf "Average marks: %.2f\n",sum/count; else print "No marks recorded."}' "$DATA_DIR/results.csv"
    awk -F',' -v s="$student" 'NR>1 && $1==s {total++; if($4=="present") present++} END {if(total) printf "Attendance: %.2f%%\n",100*present/total; else print "No attendance recorded."}' "$DATA_DIR/attendance.csv"
}

reports_menu() {
    echo "1 Generate summary  2 Student academic report  3 Export CSV  4 Background report"
    local choice; choice=$(safe_input "Choice: ") || return
    case "$choice" in
        1) local report; report=$(generate_report) && echo "Report: $report" ;;
        2) local student; student=$(safe_input "Student ID: ") || return; reports_student "$student" ;;
        3) grep -v '^$' "$DATA_DIR/students.csv" > "$REPORT_DIR/students_$(date '+%Y%m%d').csv"; echo "Exported." ;;
        4) start_background_report ;;
        *) echo "Invalid choice." ;;
    esac
}
