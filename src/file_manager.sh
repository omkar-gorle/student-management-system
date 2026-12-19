#!/usr/bin/env bash
# Storage: CSV initialisation, locking, backups.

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

# with_lock FILE COMMAND [ARGS...]: runs COMMAND while holding an exclusive lock on FILE.
# COMMAND may be a shell function. Do not call with_lock on the same file from inside
# COMMAND, because flock would wait on itself.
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

# set_csv_field FILE KEY_COL KEY SET_COL VALUE: sets SET_COL to VALUE on rows whose KEY_COL equals KEY.
# Call it under with_lock. The write goes through a temp file and an atomic rename.
set_csv_field() {
    local file="$1" kc="$2" key="$3" sc="$4" value="$5" tmp
    tmp=$(mktemp "$DATA_DIR/.update.XXXXXX") || return 1
    awk -F',' -v OFS=',' -v kc="$kc" -v key="$key" -v sc="$sc" -v val="$value" '
        NR==1 {print; next}
        $kc==key { $sc=val }
        {print}' "$file" > "$tmp" && mv -f "$tmp" "$file" || { rm -f "$tmp"; return 1; }
}

# append_row_with_id FILE PREFIX FIELD...: appends a row whose first column is a new ID.
# Prints the new ID. Call it under with_lock so two writers cannot get the same ID.
append_row_with_id() {
    local file="$1" prefix="$2" id line="" f
    shift 2
    id=$(generate_id "$file" "$prefix")
    line="$id"
    for f in "$@"; do line+=",$f"; done
    printf '%s\n' "$line" >> "$file"
    printf '%s' "$id"
}

create_backup() {
    local name
    name="backup_$(date '+%Y%m%d_%H%M%S').tar.gz"
    if tar -czf "$BACKUP_DIR/$name" -C "$PROJECT_ROOT" data logs config/app.conf 2>>"$LOG_DIR/error.log"; then
        chmod 600 "$BACKUP_DIR/$name"
        printf '%s' "$name"
    else
        rm -f "$BACKUP_DIR/$name"
        return 1
    fi
}

# restore_backup NAME: replaces data, logs and config/app.conf with an archive from BACKUP_DIR.
# The archive must contain only those paths; anything else is refused before extraction.
restore_backup() {
    local name="$1" backup entry
    backup="$BACKUP_DIR/$name"
    [[ "$name" == *.tar.gz && "$name" != */* && -f "$backup" ]] || return 1
    tar -tzf "$backup" >/dev/null 2>&1 || return 1
    while IFS= read -r entry; do
        case "$entry" in
            data|data/*|logs|logs/*|config/app.conf|config/app.conf/) ;;
            *) echo "Refusing backup: unexpected entry '$entry'." >&2; return 1 ;;
        esac
        if [[ "$entry" == /* || "$entry" == *..* ]]; then
            echo "Refusing backup: unsafe path '$entry'." >&2
            return 1
        fi
    done < <(tar -tzf "$backup")
    create_backup >/dev/null || return 1
    tar -xzf "$backup" -C "$PROJECT_ROOT"
}
