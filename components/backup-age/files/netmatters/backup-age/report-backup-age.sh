#!/usr/bin/env bash
# Finds backup files older than the retention period and reports them with
# nm-alert (check "backup-age"). n8n raises an Admin task on procedure 20505
# (Hosting - Backups beyond retention period) while there are any. Replaces
# the old root crontab line that called nma-notification/notify.pl, which
# raised a task with no procedure.
#
# Reports every run, as "ok" when nothing is old, so each check is logged.
# It only reads: nothing is deleted here. Clearing old files is for a person,
# following the procedure, as some may be weekly or monthly backups that the
# retention policy keeps.
#
# Settings, from /netmatters/fleet-agent/fleet-agent.conf:
#   BACKUP_AGE_PATHS   space-separated folders to check, default /backups/mysql
#   BACKUP_AGE_DAYS    files older than this many days count, default 90
#
# Usage: report-backup-age.sh [--dry-run]
#   --dry-run   print what would be sent instead of sending it

set -uo pipefail
export LC_ALL=C

CONF="${FLEET_CONF:-/netmatters/fleet-agent/fleet-agent.conf}"
# shellcheck disable=SC1090
[ -r "$CONF" ] && . "$CONF"
PATHS="${BACKUP_AGE_PATHS:-/backups/mysql}"
DAYS="${BACKUP_AGE_DAYS:-90}"
[[ "$DAYS" =~ ^[0-9]+$ ]] && [ "$DAYS" -gt 0 ] || { echo "BACKUP_AGE_DAYS must be a whole number of days." >&2; exit 1; }
LIST_MAX=25
NM_ALERT="${NM_ALERT:-/netmatters/fleet-agent/bin/nm-alert}"

work="$(mktemp -d /tmp/nm-backup-age.XXXXXXXX)"
trap 'rm -rf "/tmp/nm-backup-age.${work##*.}"' EXIT  # release-check: destructive-ok (our mktemp folder)
found="$work/found"
: > "$found"

checked="" missing=""
for p in $PATHS; do
  if [ -d "$p" ]; then
    checked="$checked $p"
    # epoch, size in bytes, path; never follows links
    nice -n 19 find "$p" -type f -mtime +"$DAYS" -printf '%T@\t%s\t%p\n' 2>/dev/null >> "$found"
  else
    missing="$missing $p"
  fi
done
checked="${checked# }" missing="${missing# }"

human() { numfmt --to=iec "$1" 2>/dev/null || echo "$1 bytes"; }
count="$(wc -l < "$found" | tr -d ' ')"
bytes="$(awk -F'\t' '{s += $2} END {printf "%.0f", s + 0}' "$found")"

details="$work/details"
{
  echo "Folders checked: ${checked:-none}"
  [ -n "$missing" ] && echo "Not found: $missing"
} > "$details"

if [ "$count" -gt 0 ]; then
  sort -n "$found" > "$work/sorted"
  oldest="$(head -n 1 "$work/sorted" | awk -F'\t' '{printf "%d", $1}')"
  oldest="$(date -u -d "@$oldest" +%Y-%m-%d)"
  {
    echo
    [ "$count" -gt "$LIST_MAX" ] && echo "The oldest $LIST_MAX of $count:"
    head -n "$LIST_MAX" "$work/sorted" | while IFS=$'\t' read -r t s f; do
      printf '%s  %s  %s\n' "$(date -u -d "@${t%.*}" +%Y-%m-%d)" "$(human "$s")" "$f"
    done
  } >> "$details"
  status=alert
  summary="$count backup file(s) older than $DAYS days ($(human "$bytes")), oldest $oldest"
else
  status=ok
  summary="No backup files older than $DAYS days"
fi
[ -z "$checked" ] && { status=ok; summary="No backup folders found to check"; }

dry=()
[ "${1:-}" = "--dry-run" ] && dry=(--dry-run)
"$NM_ALERT" --check backup-age --status "$status" --summary "$summary" --details-file "$details" "${dry[@]+"${dry[@]}"}"
