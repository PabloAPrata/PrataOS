#!/usr/bin/env bash
set -euo pipefail
tree=${1:?}
label=${2:?}
efi=${3:?}
output=${4:?}
refind_uki=${5:-}
refind_config=${6:-}
esp=$tree/boot/efi.img
install -d "$tree/boot"
[[ ! -e $esp && ! -e $output ]]
size=$(stat -c %s "$efi")
if [[ -n $refind_uki || -n $refind_config ]]; then
    [[ -s $refind_uki && -s $refind_config ]]
    size=$((size + $(stat -c %s "$refind_uki")))
fi
# FAT32 needs enough clusters even when the application is small.
truncate -s "$((size + 64 * 1024 * 1024))" "$esp"
mkfs.vfat -F 32 "$esp"
mmd -i "$esp" ::/EFI ::/EFI/BOOT
mcopy -i "$esp" "$efi" ::/EFI/BOOT/BOOTX64.EFI
if [[ -n $refind_uki ]]; then
    mcopy -i "$esp" "$refind_config" ::/EFI/BOOT/refind.conf
    mcopy -i "$esp" "$refind_uki" ::/EFI/BOOT/prataos.efi
fi
# The EFI image must be inside the ISO volume for optical OVMF. The GPT entry
# points to the same blocks for USB, even when El Torito encodes a zero count.
xorriso -as mkisofs -iso-level 3 -V "$label" -o "$output" \
    -efi-boot-part --efi-boot-image -e boot/efi.img -no-emul-boot "$tree"
