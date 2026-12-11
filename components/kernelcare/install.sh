#!/usr/bin/env bash
# Installs KernelCare and registers it with the licence key, then applies the
# latest live kernel patches. The key comes from KERNELCARE_KEY in
# fleet-agent.conf if set, otherwise from n8n (hosting-fleet-cln-licence).
#
# Only on servers that don't have KernelCare yet. A server that already runs
# it (including ones set up by hand before the fleet agent) is left exactly
# as it is, so a re-run never re-registers or changes anything.
#
# The installer is CloudLinux's, downloaded at install time, so the release
# checksum doesn't cover it. It adds CloudLinux's signed package repository
# and installs the kernelcare package from it.
set -euo pipefail
[ "${FLEET_TEST:-0}" = "1" ] && exit 0

if command -v kcarectl >/dev/null 2>&1; then
  echo "KernelCare is already installed, leaving it as it is"
  kcarectl --info || true
  exit 0
fi

# shellcheck disable=SC1090
. "${FLEET_CONF:-/netmatters/fleet-agent/fleet-agent.conf}"

# Automatic first installs (dpkg-repack, KernelCare from n8n) only happen on a
# newly provisioned server, when all three hold:
#   - FLEET_FIRST_INSTALLS=1 in fleet-agent.conf (bootstrap.sh --new-server
#     writes it; never set it on a server that's already in use)
#   - no release installed yet (the agent writes state/installed only after
#     a release has installed cleanly)
#   - up for less than 10 days
# Anything missing means no, so an existing server added to the fleet is never
# changed by itself. The same check is in new-server and kernelcare.
first_installs_allowed() {
  local up
  [ "${FLEET_FIRST_INSTALLS:-0}" = "1" ] || return 1
  [ -s /netmatters/fleet-agent/state/installed ] && return 1
  up="$(cut -d. -f1 /proc/uptime 2>/dev/null)"
  [[ "$up" =~ ^[0-9]+$ ]] && [ "$up" -lt 864000 ]
}

# Servers set up the old way have the key in fleet-agent.conf. Otherwise ask
# n8n, which checks the sale again, returns the shared CLN key for the
# product and records it against this server in hosting-cln-services.
if [ -z "${KERNELCARE_KEY:-}" ]; then
  # Only a newly provisioned server asks n8n (see applies.sh)
  if ! first_installs_allowed; then
    echo "Not a newly provisioned server and no KERNELCARE_KEY in fleet-agent.conf, so KernelCare isn't installed automatically"
    exit 0
  fi
  host="$(hostname -f 2>/dev/null || hostname)"
  KERNELCARE_KEY="$(curl -fsS --proto '=https' --retry 3 --max-time 60 -X POST "${N8N_BASE%/}/webhook/hosting-fleet-cln-licence" \
    -H "X-Fleet-Token: $FLEET_TOKEN" -H "Content-Type: application/json" \
    -d "$(printf '{"hostname":"%s","component":"kernelcare","mode":"allocate"}' "$host")")" || {
    echo "n8n didn't return a KernelCare key for $host" >&2; exit 1; }
  [[ "$KERNELCARE_KEY" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "n8n returned something that isn't a licence key" >&2; exit 1; }
fi

curl -fsSL --proto '=https' --max-time 120 https://kernelcare.com/installer | bash  # release-check: download-ok (CloudLinux's installer, kept out of our repo)
kcarectl --register "$KERNELCARE_KEY"
kcarectl --info
sleep 5
kcarectl --update
