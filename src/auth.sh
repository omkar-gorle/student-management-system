#!/usr/bin/env bash

hash_password() {
    printf '%s' "$1" | sha256sum | awk '{print $1}'
}

get_user_field() {
    local username="$1"; local field="$2"
    awk -F',' -v u="$username" '$3==u {print $'$field'; exit}' "$DATA_DIR/users.csv"
}

authenticate() {
    local username="$1"; local password="$2"
    local hash locked attempts status now
    hash=$(get_user_field "$username" 4)
    status=$(get_user_field "$username" 5)
    locked=$(get_user_field "$username" 7)
    attempts=$(get_user_field "$username" 6)
    now=$(date +%s)

    [[ -n "$hash" ]] || { printf 'Invalid username or password.\n'; return 1; }
    [[ "$status" == "active" ]] || { printf 'Account is inactive.\n'; return 1; }
    if [[ "$locked" =~ ^[0-9]+$ ]] && (( locked > now)); then
        printf 'Account is locked. Try again later.\n'
        return 1
    fi
    if [[ "$hash" == "$(hash_password "$password")" ]]; then
        with_lock "$DATA_DIR/users.csv" bash -c '
            tmp=$(mktemp); awk -F"," -v u="$1" -v OFS="," '\''$3==u {$6=0;$7=""} {print}'\'' "$2" > "$tmp" && mv "$tmp" "$2"
        ' _ "$username" "$DATA_DIR/users.csv"
        CURRENT_USER="$username"
        CURRENT_ROLE=$(get_user_field "$username" 2)
        printf '%s login role=%s\n' "$(date '+%F %T')" "$username" "$CURRENT_ROLE" >> "$LOG_DIR/login.log"
        log_event "AUTH" "Successful login: $username"
        return 0
    fi
    attempts=$((attempts + 1))
    local lock=""
    if (( attempts >= MAX_FAILED_LOGINS)); then
        lock=$(($(date +%s) + LOCKOUT_MINUTES * 60))
    fi
    with_lock "$DATA_DIR/users.csv" bash -c '
        tmp=$(mktemp); awk -F"," -v u="$1" -v attempts="$3" -v lock="$4" -v OFS="," '\''$3==u {$6=attempts;$7=lock} {print}'\'' "$2" > "$tmp" && mv "$tmp" "$2"
    ' _ "$username" "$DATA_DIR/users.csv" "$attempts" "$lock"
    printf 'Invalid username or password.\n'
    printf '%s failed_login user=%s\n' "$(date '+%F %T')" "$username" >> "$LOG_DIR/login.log"
    log_event "AUTH" "Failed login: $username"
    return 1
}

change_password() {
    local old="$1"; local new="$2"
    [[ ${#new} -ge 8 ]] || return 1
    local old_hash
    old_hash=$(get_user_field "$CURRENT_USER" 4)
    [[ "$old_hash" == "$(hash_password "$old")" ]] || return 2
    local new_hash; new_hash=$(hash_password "$new")
    with_lock "$DATA_DIR/users.csv" bash -c '
        tmp=$(mktemp); awk -F"," -v u="$1" -v h="$3" -v OFS="," '\''$3==u {$4=h} {print}'\'' "$2" > "$tmp" && mv "$tmp" "$2"
    ' _ "$CURRENT_USER" "$DATA_DIR/users.csv" "$new_hash"
    log_event "AUTH" "Password changed: $CURRENT_USER"
}
