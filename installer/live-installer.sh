#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/libexec/prata-installer-tools:/usr/sbin:/usr/bin:/sbin:/bin
trap 'rc=$?; logger -t prata-installer "Falha no launcher do Calamares (status $rc)."' ERR
[[ $# == 0 && $EUID == 0 && ${PKEXEC_UID:-} == "$(id -u live)" ]]
export PRATA_LIVE_UID=$PKEXEC_UID
[[ -r /opt/prataos/payload/target.squashfs ]]
umask 077
exec 8>/run/prata-calamares.lock
flock -n 8
# pkexec may reset or inherit locale variables independently of the Live.
unset LC_ALL LC_MESSAGES LANGUAGE
export LANG=pt_BR.UTF-8 HOME=/root QT_QPA_PLATFORM=xcb GDK_BACKEND=x11
unset PYTHONPATH PYTHONHOME
export PYTHONNOUSERSITE=1 PYTHONDONTWRITEBYTECODE=1
cd /
umask 022
exec /usr/bin/calamares
