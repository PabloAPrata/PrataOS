#!/bin/bash
set -euo pipefail
. /lib/dracut-lib.sh

# Only the authenticated block device is passed to the SquashFS parser.
hash=$(getarg prata.verity=)
[[ $hash =~ ^[a-f0-9]{64}$ && -b $1 ]]
[[ $(blkid -s TYPE -o value "$1") == iso9660 ]]
source_dir=/run/initramfs/prata-source
mkdir -p "$source_dir"
mount -t iso9660 -o ro,nodev,nosuid,noexec "$1" "$source_dir"
data=$(losetup --find --show --read-only "$source_dir/LiveOS/squashfs.img")
tree=$(losetup --find --show --read-only "$source_dir/LiveOS/squashfs.verity")
veritysetup open "$data" prata-verified "$tree" "$hash"
exec /sbin/prata-dmsquash-original /dev/mapper/prata-verified
