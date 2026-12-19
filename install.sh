#!/usr/bin/env bash

set -e
PROJECT_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$PROJECT_ROOT"

if ! command -v openssl >/dev/null 2>&1; then
    echo "openssl is required. Install it with: sudo apt install openssl" >&2
    exit 1
fi

chmod 700 main.sh install.sh src/*.sh tests/*.sh
mkdir -p data logs backups reports
chmod 700 data logs backups reports
touch data/users.csv data/students.csv data/teachers.csv data/departments.csv data/courses.csv data/enrollments.csv data/attendance.csv data/examinations.csv data/results.csv
for file in data/*.csv; do
    [[ -s "$file" ]] || case "$file" in
        *users.csv) echo 'id,role,username,password_hash,status,failed_attempts,locked_until' > "$file" ;;
        *students.csv) echo 'id,name,email,phone,status' > "$file" ;;
        *teachers.csv) echo 'id,name,email,department,status' > "$file" ;;
        *departments.csv) echo 'id,name' > "$file" ;;
        *courses.csv) echo 'id,name,department,teacher_id' > "$file" ;;
        *enrollments.csv) echo 'student_id,course_id' > "$file" ;;
        *attendance.csv) echo 'student_id,course_id,date,status' > "$file" ;;
        *examinations.csv) echo 'id,course_id,title,max_marks' > "$file" ;;
        *results.csv) echo 'exam_id,student_id,marks' > "$file" ;;
    esac
    chmod 600 "$file"
done
touch logs/application.log logs/login.log logs/error.log
chmod 600 logs/*.log
echo "UniManage OS installed. Run: bash ./main.sh"
