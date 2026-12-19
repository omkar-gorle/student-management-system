#!/usr/bin/env bash

set -o pipefail

log_event() {
    local level="$1"; shift
    printf '%s [%s] %s\n' "$(date '+%F %T')" "$level" "$*" >> "$LOG_DIR/application.log"
}

safe_input() {
    local prompt="$1"
    local value
    printf '%b' "$prompt"
    IFS= read -r value || return 1
    if [[ "$value" == *','* || "$value" == *$'\n'* || "$value" == *$'\r'* ]]; then
        echo "Error: commas and line breaks are not allowed." >&2
        return 1
    fi
    printf '%s' "$value"
}

secure_input() {
    local prompt="$1"
    local value
    printf '%b' "$prompt"
    IFS= read -r -s value || return 1
    printf '\n'
    [[ "$value" != *','* && "$value" != *$'\n'* && "$value" != *$'\r'* ]] || return 1
    printf '%s' "$value"
}

require_number() {
    [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]]
}

pause_menu() {
    printf '\nPress Enter to continue...'
    IFS= read -r _
}

confirm_action() {
    local answer
    printf 'Are you sure? (y/N): '
    IFS= read -r answer
    [[ "${answer,,}" == "y" || "${answer,,}" == "yes" ]]
}

csv_field() {
    local line="$1"; local index="$2"
    awk -F',' -v i="$index" '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $i); print $i}' <<< "$line"
}

generate_id() {
    local file="$1"; local prefix="$2"; local field="${3:-1}"
    local last
    last=$(awk -F',' -v prefix="$prefix" -v field="$field" '$field ~ "^" prefix {
        n=substr($field,length(prefix)+1)+0; if(n>max) max=n
    } END {print max+0}' "$file" 2>/dev/null)
    printf '%s%03d' "$prefix" "$((last + 1))"
}
