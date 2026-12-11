#!/usr/bin/env bash
set -euo pipefail
source config/dracut/95prata-verity/prata-live-root.sh
source build/repack-installer-source.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
hash=$(printf '%064d' 0)
cmdline="root=live:CDLABEL=PRATA_LIVE prata.verity=$hash module.sig_enforce=1 lockdown=integrity"
expected="PRATA_LIVE $hash"
printf '%s\0\0' "$cmdline" > "$work/cmdline"
# Reproduce 1ce2f47 without feeding a newline, then exercise the corrected reader.
if tr -d '\000' < "$work/cmdline" | prata_read_live_parameters; then
    printf 'A fixture deixou de reproduzir o erro do leitor anterior.\n' >&2
    exit 1
fi
[[ $(prata_read_uki_live_parameters "$work/cmdline") == "$expected" ]]
printf '%s' "$cmdline" > "$work/cmdline"
[[ $(prata_read_uki_live_parameters "$work/cmdline") == "$expected" ]]
printf '%s\n\0' "$cmdline" > "$work/cmdline"
[[ $(prata_read_uki_live_parameters "$work/cmdline") == "$expected" ]]
printf '%s\0 root=live:CDLABEL=PRATA_RECOVERY' "$cmdline" > "$work/cmdline"
if prata_read_uki_live_parameters "$work/cmdline"; then exit 1; fi
printf '%s\0 prata.verity=%s' "$cmdline" "$hash" > "$work/cmdline"
if prata_read_uki_live_parameters "$work/cmdline"; then exit 1; fi
printf '%s\n' "root=live:CDLABEL=PRATA_LIVE" > "$work/cmdline"
if prata_read_uki_live_parameters "$work/cmdline"; then exit 1; fi
printf 'CMDLINE_UKI_SEM_NEWLINE=OK\n'

if ! command -v xorriso >/dev/null; then
    printf 'Fixture de extração anterior não executada: xorriso ausente.\n'
    exit 0
fi
mkdir -p "$work/tree/boot" "$work/tree/LiveOS" "$work/previous" "$work/good" "$work/bad"
printf 'esp de teste\n' > "$work/tree/boot/efi.img"
printf 'squashfs de teste\n' > "$work/tree/LiveOS/squashfs.img"
printf 'verity de teste\n' > "$work/tree/LiveOS/squashfs.verity"
xorriso -as mkisofs -quiet -R -iso-level 3 -o "$work/fixture.iso" "$work/tree" > "$work/build.log" 2>&1
cp "$work/tree/boot/efi.img" "$work/previous/esp"
cp "$work/tree/LiveOS/squashfs.img" "$work/previous/squashfs"
cp "$work/tree/LiveOS/squashfs.verity" "$work/previous/verity"
prata_reuse_iso_extraction "$work/fixture.iso" "$work/previous" "$work/good" 2> "$work/compare.log"
for file in esp squashfs verity; do cmp -- "$work/previous/$file" "$work/good/$file"; done
# Preserve the length, so a size check alone would accept this change.
printf 'X' | dd of="$work/previous/squashfs" conv=notrunc status=none
if prata_reuse_iso_extraction "$work/fixture.iso" "$work/previous" "$work/bad" 2> "$work/reject.log"; then
    printf 'Reaproveitamento aceitou um SquashFS alterado.\n' >&2
    exit 1
fi
grep -Fx 'Extração anterior diverge da ISO autenticada: /LiveOS/squashfs.img' "$work/reject.log"
printf 'EXTRACAO_ANTERIOR_VERIFICADA=OK\n'

# Model libisoburn's multi-extent report without creating a multi-GiB ISO.
{
    head -c 2048 /dev/zero
    printf fim
} > "$work/multi-file"
truncate -s "$((40 * 2048))" "$work/multi.iso"
printf fim | dd of="$work/multi.iso" bs=2048 seek=32 conv=notrunc status=none
(
    xorriso() {
        printf '%s\n' "File data lba: 0 , 20 , 1 , 2048 , '/file'" \
            "File data lba: 1 , 32 , 1 , 3 , '/file'"
    }
    prata_compare_iso_member "$work/multi.iso" /file "$work/multi-file"
)
