#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/../.."
source config/dracut/95prata-verity/prata-live-root.sh
export RD_DEBUG=no
printf -v hash '%064d' 1
for label in PRATA_LIVE PRATA_RECOVERY; do
    result=$(prata_read_live_parameters <<< "root=live:CDLABEL=$label rd.live.image prata.verity=$hash rd.shell=0")
    [[ $result == "$label $hash" ]]
done

for invalid in \
    "root=live:CDLABEL=PRATA_LIVE" \
    "root=live:CDLABEL=Ventoy prata.verity=$hash" \
    "root=live:CDLABEL=PRATA_LIVE root=/dev/sdb1 prata.verity=$hash" \
    "root=live:CDLABEL=PRATA_LIVE prata.verity=$hash prata.verity=$hash" \
    "root=live:CDLABEL=PRATA_LIVE prata.verity=abcd"; do
    if prata_read_live_parameters <<< "$invalid"; then
        printf 'Linha de comando inválida aceita pelo wrapper.\n' >&2
        exit 1
    fi
done

# The script must report a PrataOS validation failure with no media argument
# even on a host without dracut-lib or dracut-getarg.
status=0
result=$(bash config/dracut/95prata-verity/prata-live-root.sh 2>&1) || status=$?
[[ $status == 1 && $result == 'PrataOS Live: '* ]]
