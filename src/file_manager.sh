#!/usr/bin/env bash

init_storage() {
    mkdir -p "$DATA_DIR" "$LOG_DIR" "$BACKUP_DIR" "$REPORT_DIR"
    declare -A headers=(
        [users.csv]="id,role,username,password_hash,status,failed_attempts,locked_until"
        [students.csv]="id,name,email,phone,status"
        [teachers.csv]="id,name,email,department,status"
        [departments.csv]="id,name"
        [courses.csv]="id,name,department,teacher_id"
        [enrollments.csv]="student_id,course_id"
        [attendance.csv]="student_id,course_id,date,status"
        [examinations.csv]="id,course_id,title,max_marks"
        [results.csv]="exam_id,student_id,marks"
    )
    for file in "${!headers[@]}"; do
        if [[ ! -f "$DATA_DIR/$file" ]]; then
            printf '%s\n' "${headers[$file]}" > "$DATA_DIR/$file"
        fi
        chmod 600 "$DATA_DIR/$file"
    done
    touch "$LOG_DIR/application.log" "$LOG_DIR/login.log" "$LOG_DIR/error.log"
    chmod 600 "$LOG_DIR"/*.log
}

with_lock() {
    local file="$1"; shift
    exec 9>"$file.lock"
    flock -x 9
    "$@"
    local rc=$?
    flock -u 9
    exec 9>&-
    return "$rc"
}

safe_replace_line() {
    local file="$1"; local id="$2"; local id_field="$3"; local new_line="$4"
    local tmp
    tmp=$(mktemp "$DATA_DIR/.update.XXXXXX")
    awk -F',' -v id="$id" -v field="$id_field" -v replacement="$new_line" '
        NR==1 {print; next}
        $field==id {print replacement; found=1; next}
        {print}
        END {if(!found) exit 42}
    ' "$file" > "$tmp"
    if [[ $? -eq 0 ]]; then
        chmod 600 "$tmp"
        mv -f "$tmp" "$file"
        return 0
    fi
    rm -f "$tmp"
    return 1
}

create_backup() {
    local name="backup_$(date '+%Y%m%d_%H%M%S').tar.gz"
    tar -czf "$BACKUP_DIR/$name" -C "$PROJECT_ROOT" data logs config/app.conf 2>>"$LOG_DIR/error.log"
    if [[ $? -eq 0 ]]; then
        chmod 600 "$BACKUP_DIR/$name"
        echo "$name"
    else
        return 1
    fi
}

restore_backup() {
    local name="$1"
    local backup="$BACKUP_DIR/$name"
    [[ -f "$backup" && "$name" == *.tar.gz ]] || return 1
    tar -tzf "$backup" >/dev/null 2>&1 || return 1
    create_backup >/dev/null
    tar -xzf "$backup" -C "$PROJECT_ROOT"
}
