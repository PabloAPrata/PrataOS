#!/usr/bin/env bash
set -euo pipefail

mode=${1:?Informe plan ou apply}
link=${2:?Informe o disco inteiro por /dev/disk/by-id/}
[[ $# == 2 && $EUID == 0 && ( $mode == plan || $mode == apply ) ]]
[[ $link =~ ^/dev/disk/by-id/[^/]+$ && -L $link ]]
disk=$(readlink -e -- "$link")
size=$(blockdev --getsize64 "$disk")
[[ $size -ge 8589934592 ]]
check_empty() {
    local signatures mounts swaps
    [[ $(readlink -e -- "$link") == "$disk" ]]
    [[ $(blockdev --getsize64 "$disk") == "$size" ]]
    [[ $(lsblk -dnro TYPE "$disk") == disk ]]
    [[ $(lsblk -nr -o TYPE "$disk") == disk ]]
    signatures=$(wipefs --no-act --noheadings --output TYPE "$disk")
    mounts=$(lsblk -dnro MOUNTPOINTS "$disk")
    swaps=$(swapon --show=NAME --noheadings --raw)
    [[ -z $signatures && -z $mounts ]]
    ! grep -Fxq -- "$disk" <<< "$swaps"
}
check_empty
printf 'Disco vazio: %s (%s), %s bytes\n' "$link" "$disk" "$size"
lsblk -d -o NAME,MODEL,SERIAL,WWN "$disk"
printf '%s\n' 'GPT: ESP FAT32 de 2 GiB e Btrfs no restante do disco.'
printf '%s\n' 'Subvolumes: @root @home @games @ai @render @cache @snapshots @swap'
[[ $mode == apply ]] || exit 0

for cmd in sgdisk mkfs.fat mkfs.btrfs udevadm btrfs chattr wipefs; do
    command -v "$cmd" >/dev/null
done
exec 9>/run/prata-storage-layout.lock
flock -n 9
token="FORMATAR ${link##*/} $size"
printf 'Digite exatamente para confirmar: %s\n' "$token"
IFS= read -r answer
[[ $answer == "$token" ]] || exit 2
check_empty
sgdisk --new=1:1MiB:+2GiB --typecode=1:ef00 --change-name=1:PRATA-ESP \
    --new=2:0:0 --typecode=2:8300 --change-name=2:PRATA-BTRFS "$disk"
blockdev --rereadpt "$disk"
udevadm settle
esp=$link-part1
btrfs_partition=$link-part2
for part in "$esp" "$btrfs_partition"; do
    [[ $(lsblk -dnro PKNAME "$part") == "${disk##*/}" ]]
done
mkfs.fat -F 32 -n PRATA_ESP "$esp"
mkfs.btrfs -L prata-root "$btrfs_partition"
top=$(mktemp -d /run/prata-layout.XXXXXX)
trap 'if mountpoint -q "$top"; then umount "$top"; fi; rmdir "$top"' EXIT
mount -o subvolid=5 "$btrfs_partition" "$top"
for name in root home games ai render cache snapshots swap; do
    btrfs subvolume create "$top/@$name"
done
chattr +C "$top/@swap"
sync
lsblk -o PATH,PARTUUID,UUID,FSTYPE "$disk"
