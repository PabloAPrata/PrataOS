#!/usr/bin/env bash
set -euo pipefail
[[ $# == 0 && $EUID == 0 && ${PKEXEC_UID:-} == "$(id -u live)" ]]
[[ -r /opt/prataos/payload/target.squashfs ]]
exec 8>/run/prata-calamares.lock
flock -n 8
# pkexec may reset or inherit locale variables independently of the Live.
unset LC_ALL LC_MESSAGES LANGUAGE
export LANG=pt_BR.UTF-8 HOME=/root QT_QPA_PLATFORM=xcb GDK_BACKEND=x11
cd /
exec /usr/bin/calamares
