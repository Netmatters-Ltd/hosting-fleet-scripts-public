#!/usr/bin/env bash
# The check runs weekly from /etc/cron.d/netmatters-backup-age through nm-run.
# Takes over from the hand-added root crontab line that found old backups and
# called nma-notification/notify.pl, so a server doesn't raise two tasks.
set -euo pipefail
root="${APPLY_ROOT:-/}"; root="${root%/}"
chmod 0755 "$root/netmatters/backup-age/report-backup-age.sh"
[ "${FLEET_TEST:-0}" = "1" ] && exit 0
current="$(crontab -l 2>/dev/null || true)"
pattern='nma-notification/notify\.pl.*Backups over 3 months old'
if printf '%s\n' "$current" | grep -qE "$pattern"; then
  printf '%s\n' "$current" > "/netmatters/fleet-agent/state/root-crontab.backup-age.$(date +%Y%m%d%H%M%S).bak"
  printf '%s\n' "$current" | { grep -vE "$pattern" || true; } | crontab -  # release-check: destructive-ok (drops only the old notify.pl backup line, backup taken above)
  echo "Removed the old backup age line from root's crontab"
fi
# The old line may live in a cron file instead; leave that for a person
if grep -lE "$pattern" /etc/crontab /etc/cron.d/* 2>/dev/null | grep -v netmatters-; then
  echo "WARNING: the old backup age notify.pl line is still in the file(s) above. Remove it by hand, or this server raises two tasks." >&2
fi
