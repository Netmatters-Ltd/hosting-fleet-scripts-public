#!/usr/bin/env bash
# Servers that keep local database backups: /backups/mysql exists (WHM
# servers), or BACKUP_AGE_PATHS is set in fleet-agent.conf.
# shellcheck disable=SC1090
. "${FLEET_CONF:-/netmatters/fleet-agent/fleet-agent.conf}"
[ -n "${BACKUP_AGE_PATHS:-}" ] && exit 0
[ -d /backups/mysql ]
