#!/usr/bin/env bash
set -euo pipefail
tree=${1:?}
label=${2:?}
efi=${3:?}
output=${4:?}
esp=$tree/boot/efi.img
install -d "$tree/boot"
[[ ! -e $esp && ! -e $output ]]
size=$(stat -c %s "$efi")
# FAT32 needs enough clusters even when the application is small.
truncate -s "$((size + 64 * 1024 * 1024))" "$esp"
mkfs.vfat -F 32 "$esp"
mmd -i "$esp" ::/EFI ::/EFI/BOOT
mcopy -i "$esp" "$efi" ::/EFI/BOOT/BOOTX64.EFI
# The EFI image must be inside the ISO volume for optical OVMF. The GPT entry
# points to the same blocks for USB, even when El Torito encodes a zero count.
xorriso -as mkisofs -iso-level 3 -V "$label" -o "$output" \
    -efi-boot-part --efi-boot-image -e boot/efi.img -no-emul-boot "$tree"
