#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $# == 0 && $EUID == 0 && ${PKEXEC_UID:-} == "$(id -u live)" ]]
[[ -r /opt/prataos/payload/target.squashfs ]]
umask 077
exec 8>/run/prata-calamares.lock
flock -n 8
# pkexec may reset or inherit locale variables independently of the Live.
unset LC_ALL LC_MESSAGES LANGUAGE
export LANG=pt_BR.UTF-8 HOME=/root QT_QPA_PLATFORM=xcb GDK_BACKEND=x11
unset PYTHONPATH PYTHONHOME
export PYTHONNOUSERSITE=1 PYTHONDONTWRITEBYTECODE=1
plan_dir=$(mktemp -d /run/prata-installer.XXXXXXXX)
trap 'rm -f -- "$plan_dir/plan.json"; rmdir -- "$plan_dir"' EXIT
export PRATA_STORAGE_PLAN="$plan_dir/plan.json"
cd /
/usr/bin/python3 /usr/lib/prata-calamares/prata-storage/main.py "$PRATA_STORAGE_PLAN"
umask 022
/usr/bin/calamares
