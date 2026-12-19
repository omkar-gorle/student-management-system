#!/usr/bin/env bash
# Authentication: password hashing, login, lockout and password changes.
#
# Stored hash formats (password_hash column):
#   pbkdf2$<iterations>$<hex salt>$<hex key>   current format (salted, iterated)
#   <64 hex characters>                         legacy unsalted SHA-256, upgraded on next login

pbkdf2_key() {
    local password="$1" salt="$2" iter="$3"
    openssl kdf -keylen 32 -kdfopt digest:SHA256 \
        -kdfopt "pass:$password" -kdfopt "hexsalt:$salt" -kdfopt "iter:$iter" PBKDF2 2>/dev/null \
        | tr -d ':\n' | tr 'A-F' 'a-f'
}

hash_password() {
    local password="$1" salt key
    salt=$(openssl rand -hex 16) || return 1
    key=$(pbkdf2_key "$password" "$salt" "$PBKDF2_ITER")
    [[ -n "$key" ]] || return 1
    printf 'pbkdf2$%s$%s$%s' "$PBKDF2_ITER" "$salt" "$key"
}

# verify_password STORED PASSWORD: returns 0 if PASSWORD matches the stored hash.
verify_password() {
    local stored="$1" password="$2"
    if [[ "$stored" == pbkdf2\$* ]]; then
        local iter salt expected actual
        IFS='$' read -r _ iter salt expected <<< "$stored"
        actual=$(pbkdf2_key "$password" "$salt" "$iter")
        [[ -n "$actual" && "$actual" == "$expected" ]]
    else
        [[ -n "$stored" && "$stored" == "$(printf '%s' "$password" | sha256sum | awk '{print $1}')" ]]
    fi
}

# Initial passwords given to new student and teacher accounts. They are checked at login
# so the user is asked to replace them.
default_password_for() {
    case "$1" in
        student) printf 'Student123!' ;;
        teacher) printf 'Teacher123!' ;;
        *) return 1 ;;
    esac
}

get_user_field() {
    local username="$1"; local field="$2"
    awk -F',' -v u="$username" -v f="$field" 'NR>1 && $3==u {print $f; exit}' "$DATA_DIR/users.csv"
}

# update_user_record USERNAME HASH ATTEMPTS LOCKED_UNTIL: an empty HASH leaves the hash unchanged.
# Call it under with_lock on users.csv.
update_user_record() {
    local username="$1" hash="$2" attempts="$3" lock="$4" tmp
    tmp=$(mktemp "$DATA_DIR/.update.XXXXXX") || return 1
    awk -F',' -v OFS=',' -v u="$username" -v h="$hash" -v a="$attempts" -v l="$lock" '
        NR==1 {print; next}
        $3==u { if (h != "") $4=h; $6=a; $7=l }
        {print}' "$DATA_DIR/users.csv" > "$tmp" && mv -f "$tmp" "$DATA_DIR/users.csv" || { rm -f "$tmp"; return 1; }
}

log_login_failure() {
    printf '%s failed_login user=%s\n' "$(date '+%F %T')" "$1" >> "$LOG_DIR/login.log"
    log_event "AUTH" "Failed login: $1"
}

authenticate() {
    local username="$1" password="$2"
    local stored status attempts locked now lock new_hash=""
    stored=$(get_user_field "$username" 4)
    status=$(get_user_field "$username" 5)
    attempts=$(get_user_field "$username" 6)
    locked=$(get_user_field "$username" 7)
    now=$(date +%s)

    if [[ -z "$stored" ]]; then
        log_login_failure "$username"
        printf 'Invalid username or password.\n'
        return 1
    fi
    [[ "$status" == "active" ]] || { printf 'Account is inactive.\n'; return 1; }
    if [[ "$locked" =~ ^[0-9]+$ ]]; then
        if (( locked > now )); then
            printf 'Account is locked. Try again later.\n'
            return 1
        fi
        attempts=0   # the lock has expired, so the failure count starts again
    fi
    [[ "$attempts" =~ ^[0-9]+$ ]] || attempts=0

    if verify_password "$stored" "$password"; then
        [[ "$stored" == pbkdf2\$* ]] || new_hash=$(hash_password "$password")
        with_lock "$DATA_DIR/users.csv" update_user_record "$username" "$new_hash" 0 ""
        CURRENT_USER="$username"
        CURRENT_ROLE=$(get_user_field "$username" 2)
        printf '%s login role=%s\n' "$(date '+%F %T')" "$username" >> "$LOG_DIR/login.log"
        log_event "AUTH" "Successful login: $username"
        return 0
    fi

    attempts=$((attempts + 1))
    lock=""
    if (( attempts >= MAX_FAILED_LOGINS )); then
        lock=$(( now + LOCKOUT_MINUTES * 60 ))
    fi
    with_lock "$DATA_DIR/users.csv" update_user_record "$username" "" "$attempts" "$lock"
    log_login_failure "$username"
    printf 'Invalid username or password.\n'
    return 1
}

# change_password OLD NEW: changes the logged-in user's password.
change_password() {
    local old="$1" new="$2" stored new_hash
    [[ ${#new} -ge 8 ]] || return 1
    stored=$(get_user_field "$CURRENT_USER" 4)
    verify_password "$stored" "$old" || return 1
    new_hash=$(hash_password "$new") || return 1
    with_lock "$DATA_DIR/users.csv" update_user_record "$CURRENT_USER" "$new_hash" 0 ""
    log_event "AUTH" "Password changed: $CURRENT_USER"
}

# Interactive version of change_password. Returns 0 on success, 1 on a wrong password or
# a short new password, and 2 if input ended.
change_password_prompt() {
    local old new
    old=$(secure_input "Old password: ") || return 2
    new=$(secure_input "New password (8+ chars): ") || return 2
    if change_password "$old" "$new"; then
        echo "Password changed."
        return 0
    fi
    echo "Password change failed: check the old password and use at least 8 characters."
    return 1
}

# After login, a student or teacher still on the initial password must choose a new one.
require_password_change_if_default() {
    local default stored rc
    default=$(default_password_for "$CURRENT_ROLE") || return 0
    while :; do
        stored=$(get_user_field "$CURRENT_USER" 4)
        verify_password "$stored" "$default" || return 0
        echo "You are still using the initial password. Please set a new one."
        change_password_prompt
        rc=$?
        (( rc == 0 || rc == 2 )) && return 0
    done
}
