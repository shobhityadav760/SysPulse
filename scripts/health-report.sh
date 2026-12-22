#!/usr/bin/env bash
set -euo pipefail

# Project 04 - Automated System Health, Drift & Compliance Reporter
# Generates a timestamped report covering SELinux, firewalld, systemd, tuned,
# NTP/chrony, storage/LVM/swap, DNF repos, and SGID/word-filter checks.

REPORT_DIR="${REPORT_DIR:-/var/log/rhcsa-health}"
LOG_JOURNAL=false
DISK_WARN_PCT="${DISK_WARN_PCT:-80}"
EXPECTED_HTTP_PORT="${EXPECTED_HTTP_PORT:-82}"
WARNINGS=0

usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Options:
  --report-dir PATH   Directory to store timestamped reports (default: /var/log/rhcsa-health)
  --log-journal       Send summary event via logger to syslog/journald
  --disk-warn PCT     Warn if any filesystem exceeds PCT% usage (default: 80)
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --report-dir) REPORT_DIR="$2"; shift ;;
        --log-journal) LOG_JOURNAL=true ;;
        --disk-warn) DISK_WARN_PCT="$2"; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
    esac
    shift
done

mkdir -p "$REPORT_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT_FILE="${REPORT_DIR}/health-${STAMP}.txt"

section() {
    printf '\n=== %s ===\n' "$1"
}

warn() {
    printf '[WARN] %s\n' "$1"
    WARNINGS=$((WARNINGS + 1))
}

generate_report() {
    printf 'RHCSA Health & Compliance Report\n'
    printf 'Host: %s\n' "$(hostname -f 2>/dev/null || hostname)"
    printf 'Timestamp (UTC): %s\n' "$STAMP"
    printf 'Kernel: %s\n' "$(uname -srm)"

    section "1. SELinux & Firewall"
    if command -v getenforce >/dev/null 2>&1; then
        SE_MODE="$(getenforce)"
        printf 'SELinux mode: %s\n' "$SE_MODE"
        [[ "$SE_MODE" == "Enforcing" ]] || warn "SELinux is not Enforcing (${SE_MODE})"
    else
        printf 'getenforce not available on this OS.\n'
    fi
    if command -v semanage >/dev/null 2>&1; then
        if semanage port -l 2>/dev/null | awk '$1=="http_port_t" && $2=="tcp"' | grep -qw "$EXPECTED_HTTP_PORT"; then
            printf 'SELinux http_port_t includes TCP/%s\n' "$EXPECTED_HTTP_PORT"
        else
            warn "SELinux http_port_t missing TCP/${EXPECTED_HTTP_PORT}"
        fi
    fi
    if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
        printf 'firewalld open ports: %s\n' "$(firewall-cmd --list-ports)"
    fi

    section "2. Systemd Failed Units"
    if command -v systemctl >/dev/null 2>&1; then
        FAILED="$(systemctl --failed --no-legend --plain 2>/dev/null || true)"
        if [[ -z "$FAILED" ]]; then
            printf 'No failed systemd units.\n'
        else
            printf '%s\n' "$FAILED"
            warn "One or more systemd units are in a failed state"
        fi
    else
        printf 'systemctl not available on this OS.\n'
    fi

    section "3. Performance Tuning (tuned)"
    if command -v tuned-adm >/dev/null 2>&1; then
        ACTIVE="$(tuned-adm active 2>/dev/null | awk -F': ' '{print $2}' || true)"
        REC="$(tuned-adm recommended 2>/dev/null || true)"
        printf 'Active: %s | Recommended: %s\n' "${ACTIVE:-unknown}" "${REC:-unknown}"
        if [[ -n "$ACTIVE" && -n "$REC" && "$ACTIVE" != "$REC" ]]; then
            warn "tuned profile drift (active=${ACTIVE}, recommended=${REC})"
        fi
    else
        printf 'tuned-adm not available on this OS.\n'
    fi

    section "4. Time Synchronization (chrony / timedatectl)"
    if command -v timedatectl >/dev/null 2>&1; then
        timedatectl status 2>/dev/null | grep -E 'Local time|Universal time|System clock synchronized|NTP service' || true
    fi
    if command -v chronyc >/dev/null 2>&1; then
        chronyc tracking 2>/dev/null | head -n 8 || true
    fi

    section "5. Disk, LVM & Swap"
    df -hP | awk 'NR==1 || $1 ~ /^\/dev\//'
    while read -r fs pct mount; do
        pct_num="${pct%%%}"
        if [[ "$pct_num" =~ ^[0-9]+$ && "$pct_num" -ge "$DISK_WARN_PCT" ]]; then
            warn "Filesystem ${mount} (${fs}) usage is ${pct} (>= ${DISK_WARN_PCT}%)"
        fi
    done < <(df -P | awk 'NR>1 && $1 ~ /^\/dev\// {print $1, $5, $6}')

    if command -v lvs >/dev/null 2>&1; then
        lvs --noheadings -o vg_name,lv_name,lv_size,lv_attr 2>/dev/null || true
    fi
    if command -v swapon >/dev/null 2>&1; then
        swapon --show 2>/dev/null || true
    fi

    section "6. Repositories (dnf/yum)"
    if command -v dnf >/dev/null 2>&1; then
        dnf repolist --enabled 2>/dev/null || warn "dnf repolist failed"
    fi

    section "7. SGID Binaries under /usr (<10M) Summary"
    if [[ -d /usr ]]; then
        SGID_COUNT="$({ find /usr -xdev -type f -size -10M -perm -2000 2>/dev/null || true; } | wc -l | tr -d ' ')"
        printf 'SGID regular files under /usr (<10M): %s\n' "$SGID_COUNT"
    fi

    section "Summary"
    printf 'Total warnings: %d\n' "$WARNINGS"
}

generate_report | tee "$REPORT_FILE"

if $LOG_JOURNAL && command -v logger >/dev/null 2>&1; then
    logger -t rhcsa-health "Report saved to ${REPORT_FILE} (warnings=${WARNINGS})"
fi
