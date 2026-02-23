#!/bin/bash

# opkssh account/org to authenticate against
OPKSSH_ACCOUNT="skaiam"
# Default opkssh key location
KEY_PATH="$HOME/.ssh/id_ecdsa"
# Threshold in seconds for certificate expiry (e.g., 3600 = 1 hour)
CERT_EXPIRY_THRESHOLD=3600
# Assumed max key lifetime in seconds (12 hours)
KEY_MAX_AGE=43200
# Fallback key age threshold when cert expiry cannot be parsed:
# re-auth at (12 hours - CERT_EXPIRY_THRESHOLD)
KEY_AGE_THRESHOLD=$((KEY_MAX_AGE - CERT_EXPIRY_THRESHOLD))

if [ "$KEY_AGE_THRESHOLD" -lt 0 ]; then
    KEY_AGE_THRESHOLD=0
fi

opkssh_login() {
    opkssh login "$OPKSSH_ACCOUNT"
}

get_mtime_epoch() {
    # macOS: stat -f %m, Linux: stat -c %Y
    local path="$1"
    local mtime=""
    if mtime=$(stat -f %m "$path" 2>/dev/null); then
        echo "$mtime"
        return 0
    fi
    if mtime=$(stat -c %Y "$path" 2>/dev/null); then
        echo "$mtime"
        return 0
    fi
    return 1
}

parse_expiry_epoch() {
    # Expecting "Jun  2 12:00:00 2026 GMT" from openssl x509 -enddate
    local expiry="$1"
    local epoch=""
    if epoch=$(date -d "$expiry" +%s 2>/dev/null); then
        echo "$epoch"
        return 0
    fi
    if epoch=$(date -j -f "%b %e %T %Y %Z" "$expiry" +%s 2>/dev/null); then
        echo "$epoch"
        return 0
    fi
    return 1
}

# 1. Check if the key exists
if [ ! -f "$KEY_PATH" ]; then
    echo "No opkssh key found. Logging in..."
    opkssh_login
else
    # 2. Extract the 'Not After' date from the certificate/key
    # Note: opkssh embeds the PK token in the SSH key. 
    # We check the file's metadata or certificate validity if using SSH certs.
    EXPIRY_DATE=$(openssl x509 -enddate -noout -in "$KEY_PATH" 2>/dev/null | cut -d= -f2)
    
    if [ -z "$EXPIRY_DATE" ]; then
        # If it's not a standard X509 (some opkssh versions), use key file age
        # and re-auth at (12h - CERT_EXPIRY_THRESHOLD).
        MTIME_EPOCH=$(get_mtime_epoch "$KEY_PATH")
        if [ -z "$MTIME_EPOCH" ]; then
            echo "Unable to read key mtime. Re-logging..."
            opkssh_login
            exit 0
        fi
        FILE_AGE=$(($(date +%s) - MTIME_EPOCH))
        if [ "$FILE_AGE" -gt "$KEY_AGE_THRESHOLD" ]; then
            echo "Key age exceeded threshold. Re-logging..."
            opkssh_login
        fi
    else
        # 3. Compare dates if expiry date was found
        EXPIRY_EPOCH=$(parse_expiry_epoch "$EXPIRY_DATE")
        if [ -z "$EXPIRY_EPOCH" ]; then
            echo "Unable to parse expiry date. Re-logging..."
            opkssh_login
            exit 0
        fi
        NOW_EPOCH=$(date +%s)
        
        if [ $((EXPIRY_EPOCH - NOW_EPOCH)) -lt "$CERT_EXPIRY_THRESHOLD" ]; then
            echo "Key expiring soon or expired. Re-logging..."
            opkssh_login
        fi
    fi
fi
