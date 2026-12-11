#!/usr/bin/env bash
# The report runs daily from /etc/cron.d/netmatters-access-report through
# nm-run. Until a server has sent its first report, each install also sends
# one straight away, in the background so the rest of the release isn't held
# up. Output goes to /netmatters/logs/access-report-first.log. 9>&- closes
# the agent's lock, so the report doesn't hold it while it runs.
set -euo pipefail
root="${APPLY_ROOT:-/}"; root="${root%/}"
chmod 0755 "$root/netmatters/access/report-access.sh"

if [ -z "$root" ] && [ ! -f /netmatters/access/last-sent ]; then
  mkdir -p /netmatters/logs
  if command -v setsid >/dev/null 2>&1; then
    setsid /netmatters/access/report-access.sh > /netmatters/logs/access-report-first.log 2>&1 < /dev/null 9>&- &
  else
    nohup /netmatters/access/report-access.sh > /netmatters/logs/access-report-first.log 2>&1 < /dev/null 9>&- &
  fi
  echo "First access report started in the background"
fi
