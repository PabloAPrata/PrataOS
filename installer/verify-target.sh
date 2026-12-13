#!/usr/bin/env bash
set -euo pipefail
target=${1:?Informe o root do Calamares}
[[ $target =~ ^/tmp/calamares-root-[[:alnum:]_-]+$ ]]
[[ $(findmnt --mountpoint "$target" -no FSTYPE) == btrfs ]]
[[ $(findmnt --mountpoint "$target/boot/efi" -no FSTYPE) == vfat ]]
root_device=$(findmnt --mountpoint "$target" -nvo SOURCE)
efi_device=$(findmnt --mountpoint "$target/boot/efi" -nvo SOURCE)
[[ $(lsblk -dnro PARTTYPE "$root_device") == 4f68bce3-e8cd-4db1-96e7-fbcaf984b709 ]]
[[ $(lsblk -dnro PARTTYPE "$efi_device") == c12a7328-f81f-11d2-ba4b-00a0c93ec93b ]]
parent=$(lsblk -dpnro PKNAME "$root_device")
[[ -b $parent && $parent == "$(lsblk -dpnro PKNAME "$efi_device")" ]]
types=$(lsblk -nro PARTTYPE "$parent")
[[ $(grep -Fxc '4f68bce3-e8cd-4db1-96e7-fbcaf984b709' <<< "$types") == 1 ]]
for mount in home var/cache var/log; do
    [[ $(findmnt --mountpoint "$target/$mount" -no FSTYPE) == btrfs ]]
done
