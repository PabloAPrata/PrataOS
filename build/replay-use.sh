#!/usr/bin/env bash
# Reproduce the installed variants of packages whose desktop defaults differ.
set -euo pipefail
vdb=${1:?Informe a VDB do Target}
for item in 'app-arch/unzip-6.0_p31-r1 natspec' 'app-text/xmlto-0.0.28-r11 text'; do
    read -r cpv flag <<< "$item"
    use=$vdb/$cpv/USE
    [[ -f $use ]] || continue
    if grep -Eq "(^|[[:space:]])$flag([[:space:]]|$)" "$use"; then
        printf '=%s %s\n' "$cpv" "$flag"
    else
        printf '=%s -%s\n' "$cpv" "$flag"
    fi
done
