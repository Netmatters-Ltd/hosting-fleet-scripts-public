#!/usr/bin/env bash
# Only on a newly provisioned server, during its first release install
# (first_installs_allowed below). Servers already in use never match, so
# nothing in this component ever runs on them.
#
# For now it only sets up what package-updates needs, so it covers the same
# servers: Ubuntu/Debian with nginx, no cPanel, not opted out with
# FLEET_UPDATES=0.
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

first_installs_allowed || exit 1
[ "${FLEET_UPDATES:-1}" = "0" ] && exit 1
[ -d /usr/local/cpanel ] && exit 1
command -v apt-get >/dev/null 2>&1 || exit 1  # release-check: portable-ok (guard)
command -v nginx >/dev/null 2>&1 || exit 1
exit 0
