#!/bin/bash
# prata-qa-engine — controla o Engine de QA (D-Bus org.prataos.Installer1).
# Uso: prata-qa-engine {start|stop|restart|status|enable|disable}
set -euo pipefail
case ${1:-status} in
  start|stop|restart|status|enable|disable)
    systemctl "$1" prata-qa-engine.service
    ;;
  *)
    echo "Uso: $0 {start|stop|restart|status|enable|disable}" >&2
    exit 2
    ;;
esac
