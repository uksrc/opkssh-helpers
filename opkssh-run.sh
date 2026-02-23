#!/bin/bash

# Default opkssh key location
KEY_PATH="$HOME/.ssh/id_ecdsa"
# Threshold in seconds (e.g., 3600 for 1 hour before expiry)
THRESHOLD=3600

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
    opkssh login skaiam
else
    # 2. Extract the 'Not After' date from the certificate/key
    # Note: opkssh embeds the PK token in the SSH key. 
    # We check the file's metadata or certificate validity if using SSH certs.
    EXPIRY_DATE=$(openssl x509 -enddate -noout -in "$KEY_PATH" 2>/dev/null | cut -d= -f2)
    
    if [ -z "$EXPIRY_DATE" ]; then
        # If it's not a standard X509 (some opkssh versions), check file age vs 24h default
        # or just force a login if the key is older than 23 hours.
        MTIME_EPOCH=$(get_mtime_epoch "$KEY_PATH")
        if [ -z "$MTIME_EPOCH" ]; then
            echo "Unable to read key mtime. Re-logging..."
            opkssh login skaiam
            exit 0
        fi
        FILE_AGE=$(($(date +%s) - MTIME_EPOCH))
        if [ "$FILE_AGE" -gt 39600 ]; then # 12 hours
            echo "Key is near 12h limit. Re-logging..."
            opkssh login skaiam
        fi
    else
        # 3. Compare dates if expiry date was found
        EXPIRY_EPOCH=$(parse_expiry_epoch "$EXPIRY_DATE")
        if [ -z "$EXPIRY_EPOCH" ]; then
            echo "Unable to parse expiry date. Re-logging..."
            opkssh login skaiam
            exit 0
        fi
        NOW_EPOCH=$(date +%s)
        
        if [ $((EXPIRY_EPOCH - NOW_EPOCH)) -lt $THRESHOLD ]; then
            echo "Key expiring soon or expired. Re-logging..."
            opkssh login skaiam
        fi
    fi
fi
