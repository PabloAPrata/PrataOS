#!/usr/bin/env bash
set -euo pipefail
for tool in xorriso mcopy mmd mkfs.vfat; do
    if ! command -v "$tool" >/dev/null; then
        printf 'Fixture de ESP não executada: %s ausente.\n' "$tool"
        exit 0
    fi
done
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/tree"
printf 'fixture\n' > "$work/tree/ventoy.dat"
printf 'efi de teste\n' > "$work/original.efi"
bash build/pack-secure-iso.sh "$work/tree" PRATA_LIVE "$work/original.efi" "$work/original.iso" 2> "$work/pack.log"
cp "$work/tree/boot/efi.img" "$work/changed.fat"
printf 'efi diferente\n' > "$work/changed.efi"
mcopy -o -i "$work/changed.fat" "$work/changed.efi" ::/EFI/BOOT/BOOTX64.EFI
bash tests/personal/qa-replace-esp.sh "$work/original.iso" "$work/changed.fat" "$work/changed.iso"
xorriso -osirrox on -indev "$work/changed.iso" -extract /boot/efi.img "$work/readback.fat" \
    -extract /ventoy.dat "$work/marker" 2> "$work/readback.log"
cmp "$work/changed.fat" "$work/readback.fat"
cmp "$work/marker" "$work/tree/ventoy.dat"
cmp -n 32768 "$work/original.iso" "$work/changed.iso"
for image in original changed; do
    xorriso -indev "$work/$image.iso" -report_el_torito plain > "$work/$image.torito" 2> "$work/$image.log"
done
cmp "$work/original.torito" "$work/changed.torito"
printf 'ESP_FIXTURE_SUBSTITUIDA_COM_GEOMETRIA_PRESERVADA=OK\n'
