#!/usr/bin/env bash
set -euo pipefail
# Dracut passes a staged root. glibc requires absolute include globs with -r.
if [[ $# == 4 && $1 == -r && $3 == -f && $4 == /etc/ld.so.conf ]]; then
    main=$2/etc/ld.so.conf
    if [[ -e $main ]]; then
        [[ -f $main && ! -L $main ]]
        sed -i -E 's@^([[:space:]]*include[[:space:]]+)ld\.so\.conf\.d/@\1/etc/ld.so.conf.d/@' "$main"
    fi
fi
exec ldconfig "$@"
