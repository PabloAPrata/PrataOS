#!/usr/bin/env bash
set -euo pipefail
[[ $# == 0 && $EUID == 0 && ${PKEXEC_UID:-} == "$(id -u live)" ]]
[[ -r /opt/prataos/payload/target.squashfs ]]
exec 8>/run/prata-calamares.lock
flock -n 8
export HOME=/root QT_QPA_PLATFORM=xcb GDK_BACKEND=x11
cd /
exec /usr/bin/calamares
