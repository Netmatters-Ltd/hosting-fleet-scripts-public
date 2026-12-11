#!/usr/bin/env bash
# First release on a new server only (see applies.sh). Installs dpkg-repack,
# so nm-safe-update.sh (package-updates) can rebuild a rollback copy of an
# installed package even after the repository has dropped that version (the
# sury PHP repository drops old versions quickly).
#
# Installs dpkg-repack and its dependencies only, and skips it if that would
# upgrade or remove anything already installed. A failure is logged but
# never fails the release; on older servers, install it by hand if wanted.
# The apt calls share one time limit well inside the agent's 600 seconds for
# an install.sh, so a held apt lock can't turn into a failed release.
set -euo pipefail
[ "${FLEET_TEST:-0}" = "1" ] && exit 0
root="${APPLY_ROOT:-/}"; root="${root%/}"
[ -z "$root" ] || exit 0   # only on the real server, not a test unpack

command -v dpkg-repack >/dev/null 2>&1 && { echo "dpkg-repack is already installed"; exit 0; }  # release-check: portable-ok (applies.sh only allows apt servers)

# Wait up to 2 minutes per apt call for unattended-upgrades (apt 1.9.11+,
# older apt ignores it), and stop package prompts waiting for an answer
APT=(timeout 150 apt-get -o DPkg::Lock::Timeout=120)  # release-check: portable-ok (applies.sh only allows apt servers)
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l NEEDRESTART_SUSPEND=1

if ! plan="$("${APT[@]}" install -s dpkg-repack 2>&1)"; then  # release-check: portable-ok (applies.sh only allows apt servers)
  "${APT[@]}" update -qq || true  # release-check: destructive-ok (refreshes package lists only)
  plan="$("${APT[@]}" install -s dpkg-repack 2>&1)" || { echo "WARNING: dpkg-repack can't be installed here: $(tail -1 <<<"$plan")"; exit 0; }  # release-check: portable-ok (applies.sh only allows apt servers)
fi
if grep -qE '^(Remv |Inst [^ ]+ \[)' <<<"$plan"; then
  echo "WARNING: installing dpkg-repack would change other packages, so not installing it:"  # release-check: portable-ok (applies.sh only allows apt servers)
  grep -E '^(Inst|Remv) ' <<<"$plan" || true
  exit 0
fi
if "${APT[@]}" install -y -q dpkg-repack; then  # release-check: portable-ok (applies.sh only allows apt servers)
  echo "dpkg-repack installed"  # release-check: portable-ok (applies.sh only allows apt servers)
else
  echo "WARNING: dpkg-repack didn't install; nm-safe-update.sh may refuse updates it can't make a rollback copy for"  # release-check: portable-ok (applies.sh only allows apt servers)
fi
exit 0
