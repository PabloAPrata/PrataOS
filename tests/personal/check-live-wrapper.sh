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

# The device selected by udev may be optical or a device mapper. Probe its
# content, rather than trusting the path or a cached filesystem identity.
blkid() {
    [[ $# == 7 && $1 == -p && $2 == -s && $4 == -o && $5 == value && $6 == -- ]] || return 2
    case "$3" in
        TYPE) printf '%s\n' "$fixture_type" ;;
        LABEL) printf '%s\n' "$fixture_label" ;;
        *) return 2 ;;
    esac
}
fixture_type=iso9660 fixture_label=PRATA_LIVE
prata_check_media /dev/sr0 PRATA_LIVE
prata_check_media /dev/mapper/ventoy PRATA_LIVE
fixture_type=exfat fixture_label=Ventoy
if (prata_check_media /dev/sdb1 PRATA_LIVE) 2>/dev/null; then
    printf 'O wrapper aceitou a partição que contém o arquivo ISO.\n' >&2
    exit 1
fi
fixture_type=iso9660 fixture_label=PRATA_RECOVERY
if (prata_check_media /dev/mapper/ventoy PRATA_LIVE) 2>/dev/null; then
    printf 'O wrapper aceitou o label da edição incorreta.\n' >&2
    exit 1
fi

# The script must report a PrataOS validation failure with no media argument
# even on a host without dracut-lib or dracut-getarg.
status=0
result=$(bash config/dracut/95prata-verity/prata-live-root.sh 2>&1) || status=$?
[[ $status == 1 && $result == 'PrataOS Live: '* ]]
