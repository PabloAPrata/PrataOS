#!/usr/bin/env bash
# Called only in the signed Recovery guest launched by ventoy-setup.
set -euo pipefail
[[ $EUID == 0 && $(hostnamectl --static) == prataos-recovery &&
    -c /dev/ttyS0 && -b /dev/disk/by-label/PRATA_VTOY_SETUP ]]
systemd-detect-virt --vm --quiet
exec > >(tee /dev/ttyS0) 2>&1
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
usb=$(lsblk -dnpo PATH,SERIAL,TRAN,RO,TYPE |
    awk '$2=="PRATA_VENTOY_QA" && $3=="usb" && $4==0 && $5=="disk" {print $1; ++n} END {exit n!=1}')
[[ $usb =~ ^/dev/sd[a-z]+$ && -b $usb ]]
[[ $(lsblk -nrpo TYPE "$usb") == disk ]]
for edition in valid invalid; do
    media=/dev/disk/by-id/virtio-PRATA_VTOY_$edition
    [[ -b $media && $(blockdev --getro "$media") == 1 ]]
    expected=$(cat "$base/$edition.sha256")
    [[ $expected =~ ^[a-f0-9]{64}$ ]]
done
work=$(mktemp -d)
mount_dir=$work/usb
mkdir "$mount_dir"
printf '%s  %s\n' 7eaa775fc5ecaef75ee81b5f0e98c976560db8e1d4032190ea8d70144da1e4a9 \
    "$base/ventoy-1.1.19-linux.tar.gz" | sha256sum --strict -c -
tar -xzf "$base/ventoy-1.1.19-linux.tar.gz" -C "$work"
(
    cd "$work/ventoy-1.1.19"
    sh Ventoy2Disk.sh -i -s -g "$usb" <<< $'y\ny'
)
udevadm settle
mount -t exfat -o nosuid,nodev,noexec "${usb}1" "$mount_dir"
trap 'umount -- "$mount_dir"' EXIT
mkdir "$mount_dir/ventoy"
printf '%s\n' '{"control":[{"VTOY_SECURE_BOOT_POLICY":"1"}]}' > "$mount_dir/ventoy/ventoy.json"
for edition in valid invalid; do
    media=/dev/disk/by-id/virtio-PRATA_VTOY_$edition
    cp -- "$media" "$mount_dir/Prata-$edition.iso"
    printf '%s  %s\n' "$(cat "$base/$edition.sha256")" "$mount_dir/Prata-$edition.iso" |
        sha256sum --strict -c -
done
umount -- "$mount_dir"
trap - EXIT
printf 'PRATA_QA_VENTOY_USB=OK version=1.1.19 policy=1\n'
