#!/usr/bin/env bash
# Normalize older K2 values for the Linux 7.3 Kconfig types.
set -euo pipefail
exec awk '
    # These hidden booleans are selected by the corresponding 7.3 users.
    /^CONFIG_(NETFILTER_NETLINK|MULTIPLEXER)=m$/ { next }
    # The old boolean panic policy is now a count of soft lockups.
    /^CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC=y$/ { print "CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC=1"; next }
    /^CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC=n$/ || /^# CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC is not set$/ {
        print "CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC=0"
        next
    }
    { print }
' "${1:?Informe a configuração K2 autêntica}"
