#!/usr/bin/env bash
# Shared helpers: logging, input handling and CSV lookups.

log_event() {
    local level="$1"; shift
    printf '%s [%s] %s\n' "$(date '+%F %T')" "$level" "$*" >> "$LOG_DIR/application.log"
}

# Prompts go to stderr so that $(safe_input ...) captures only what the user typed.
_prompt() {
    printf '%b' "$1" >&2
}

_trim() {
    local v="$1"
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    printf '%s' "$v"
}

# Reads a line that will be stored in a CSV field. Commas are rejected because
# the CSV files have no quoting. Returns 1 at end of input.
safe_input() {
    local value
    _prompt "$1"
    IFS= read -r value || return 1
    value="${value%$'\r'}"
    value=$(_trim "$value")
    if [[ "$value" == *','* ]]; then
        echo "Error: commas are not allowed in this field." >&2
        return 1
    fi
    printf '%s' "$value"
}

# Reads a password without echoing it. Commas are allowed because passwords are
# hashed and never stored as plain CSV text. Returns 1 at end of input.
secure_input() {
    local value
    _prompt "$1"
    IFS= read -r -s value || { printf '\n' >&2; return 1; }
    printf '\n' >&2
    value="${value%$'\r'}"
    printf '%s' "$value"
}

# Reads a menu choice or other free text. Returns 1 only at end of input.
read_line() {
    local value
    _prompt "$1"
    IFS= read -r value || return 1
    value="${value%$'\r'}"
    printf '%s' "$(_trim "$value")"
}

require_number() {
    [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]]
}

pause_menu() {
    printf '\nPress Enter to continue...' >&2
    IFS= read -r _ || return 1
}

confirm_action() {
    local answer
    _prompt 'Are you sure? (y/N): '
    IFS= read -r answer || return 1
    answer=$(_trim "$answer")
    answer="${answer,,}"
    [[ "$answer" == "y" || "$answer" == "yes" ]]
}

# csv_exists FILE COLUMN VALUE: true if a data row has VALUE in COLUMN.
csv_exists() {
    awk -F',' -v c="$2" -v v="$3" 'NR>1 && $c==v {found=1} END{exit !found}' "$1"
}

# active_exists FILE COLUMN VALUE: like csv_exists, but the row must have status "active" (column 5).
active_exists() {
    awk -F',' -v c="$2" -v v="$3" 'NR>1 && $c==v && $5=="active" {found=1} END{exit !found}' "$1"
}

is_enrolled() {
    awk -F',' -v s="$1" -v c="$2" 'NR>1 && $1==s && $2==c {found=1} END{exit !found}' "$DATA_DIR/enrollments.csv"
}

generate_id() {
    local file="$1"; local prefix="$2"; local field="${3:-1}"
    local last
    last=$(awk -F',' -v prefix="$prefix" -v field="$field" '$field ~ "^" prefix {
        n=substr($field,length(prefix)+1)+0; if(n>max) max=n
    } END {print max+0}' "$file" 2>/dev/null)
    printf '%s%03d' "$prefix" "$((last + 1))"
}
