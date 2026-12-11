#!/usr/bin/env bash
# KernelCare belongs on a server when it isn't a container (KernelCare patches
# the host's kernel, which a container can't) and either:
#   - fleet-agent.conf has KERNELCARE_KEY (servers set up the old way), or
#   - n8n says KernelCare has been sold for this server. n8n checks
#     hosting-cln-services and changes nothing on this call. This route is
#     for newly provisioned servers only (first_installs_allowed below). A
#     server already in use is never given KernelCare automatically, however
#     old its sale: someone adds KERNELCARE_KEY to its fleet-agent.conf, or
#     installs it by hand.
#
# A server that already runs KernelCare is left out: install.sh would leave it
# alone anyway, and this saves asking n8n on every release.
#
# Any failure to reach n8n counts as "not sold", so a refusal or an outage
# skips the component instead of failing the whole release.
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

if command -v systemd-detect-virt >/dev/null 2>&1 && systemd-detect-virt --container >/dev/null 2>&1; then
  exit 1
fi
[ -n "${KERNELCARE_KEY:-}" ] && exit 0
command -v kcarectl >/dev/null 2>&1 && exit 1
first_installs_allowed || exit 1   # not a newly provisioned server: never automatic
[ -n "${N8N_BASE:-}" ] && [ -n "${FLEET_TOKEN:-}" ] || exit 1

host="$(hostname -f 2>/dev/null || hostname)"
reply="$(curl -fsS --proto '=https' --max-time 30 -X POST "${N8N_BASE%/}/webhook/hosting-fleet-cln-licence" \
  -H "X-Fleet-Token: $FLEET_TOKEN" -H "Content-Type: application/json" \
  -d "$(printf '{"hostname":"%s","component":"kernelcare","mode":"check"}' "$host")" 2>&1)" || {
  echo "KernelCare not licensed for $host: $reply"
  exit 1
}
echo "KernelCare licensed for $host: $reply"
exit 0
