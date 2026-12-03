#!/usr/bin/env bash
# Prepara somente o disco VMware vazio da Builder durante o boot Live.
set -euo pipefail
stage=/run/gentoo-bootstrap/stage3-amd64-systemd-20261129T170102Z.tar.xz
[[ -d /sys/firmware/efi && -f "$stage" ]]
gpg --batch --homedir /run/gentoo-bootstrap --verify "$stage.asc" "$stage"
[[ $(cat /sys/class/block/sda/device/vendor | xargs) == VMware, ]]
[[ $(blockdev --getsize64 /dev/sda) == 322122547200 ]]
[[ $(lsblk -nr -o TYPE /dev/sda | wc -l) == 1 ]]
[[ -z $(blkid -p -o value -s TYPE /dev/sda 2>/dev/null || true) ]]
sgdisk -n 1:1MiB:+1GiB -t 1:ef00 -c 1:EFI -n 2:0:0 -t 2:8300 -c 2:gentoo-builder /dev/sda
partprobe /dev/sda
udevadm settle
mkfs.vfat -F 32 -n BUILDER_EFI /dev/sda1
mkfs.btrfs -L gentoo-builder /dev/sda2
mount /dev/sda2 /mnt/gentoo
mkdir -p /mnt/gentoo/boot
mount /dev/sda1 /mnt/gentoo/boot
tar xpf "$stage" --xattrs-include='*.*' --numeric-owner -C /mnt/gentoo
cp -L /etc/resolv.conf /mnt/gentoo/etc/resolv.conf
mkdir -p /mnt/gentoo/root/.ssh
install -m 600 /root/.ssh/authorized_keys /mnt/gentoo/root/.ssh/authorized_keys
chmod 700 /mnt/gentoo/root/.ssh
root_uuid=$(blkid -s UUID -o value /dev/sda2)
efi_uuid=$(blkid -s UUID -o value /dev/sda1)
printf 'UUID=%s / btrfs defaults 0 0\nUUID=%s /boot vfat umask=0077 0 2\n' "$root_uuid" "$efi_uuid" > /mnt/gentoo/etc/fstab
printf 'gentoo-builder\n' > /mnt/gentoo/etc/hostname
printf 'LANG=en_US.UTF-8\n' > /mnt/gentoo/etc/locale.conf
mkdir -p /mnt/gentoo/etc/systemd/network
printf '[Match]\nName=en*\n\n[Network]\nDHCP=yes\n' > /mnt/gentoo/etc/systemd/network/20-wired.network
printf 'root=%s\nesp=%s\n' "$root_uuid" "$efi_uuid"
