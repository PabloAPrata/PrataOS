#!/usr/bin/env bash
# Prepara somente o VMDK vazio de 100 GiB da VM Testing, anexado como sdb.
set -euo pipefail
source_root=/var/lib/gentoo-performance/rootfs/zen3
test_root=/mnt/gentoo-testing
disk=/dev/sdb
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x "$source_root/bin/systemctl" ]]
for cmd in sgdisk blockdev udevadm mkfs.vfat mkfs.btrfs rsync bootctl; do command -v "$cmd" >/dev/null; done
[[ $(cat /sys/class/block/sdb/device/vendor | xargs) == VMware, ]]
[[ $(blockdev --getsize64 "$disk") == 107374182400 ]]
[[ $(lsblk -nr -o TYPE "$disk" | wc -l) == 1 ]]
[[ -z $(wipefs -n -O TYPE "$disk") ]]
[[ -z $(findmnt -rn -S "$disk" || true) ]]
mkdir -p "$test_root"
mountpoint -q "$test_root" && { echo 'Destino ja montado' >&2; exit 1; }
cleanup() { if mountpoint -q "$test_root"; then umount -R "$test_root" || echo 'Falha ao desmontar' >&2; fi; }
trap cleanup EXIT
sgdisk -n 1:1MiB:+1GiB -t 1:ef00 -c 1:TEST-EFI -n 2:0:0 -t 2:8300 -c 2:TEST-ROOT "$disk"
blockdev --rereadpt "$disk"; udevadm settle
mkfs.vfat -F 32 -n TEST_EFI "${disk}1"
mkfs.btrfs -L test-root "${disk}2"
mount "${disk}2" "$test_root"
mkdir -p "$test_root/boot"
mount "${disk}1" "$test_root/boot"
rsync -aHAX --numeric-ids --exclude='/boot/*' --exclude='/var/cache/binpkgs/*' --exclude='/var/cache/distfiles/*' "$source_root/" "$test_root/"
version=$(uname -r)
[[ -r "/boot/kernel-$version" && -r "/boot/initramfs-$version.img" && -d "/usr/lib/modules/$version" ]]
cp "/boot/kernel-$version" "$test_root/boot/"
cp "/boot/initramfs-$version.img" "$test_root/boot/"
mkdir -p "$test_root/usr/lib/modules"
rsync -a "/usr/lib/modules/$version" "$test_root/usr/lib/modules/"
bootctl --esp-path="$test_root/boot" --no-variables install
mkdir -p "$test_root/boot/loader/entries"
rootid=$(blkid -s UUID -o value "${disk}2")
espid=$(blkid -s UUID -o value "${disk}1")
printf 'UUID=%s / btrfs defaults 0 0\nUUID=%s /boot vfat umask=0077 0 2\n' "$rootid" "$espid" > "$test_root/etc/fstab"
printf 'default testing.conf\ntimeout 3\n' > "$test_root/boot/loader/loader.conf"
printf 'title Gentoo Testing\nlinux /kernel-%s\ninitrd /initramfs-%s.img\noptions root=UUID=%s rootfstype=btrfs rw\n' "$version" "$version" "$rootid" > "$test_root/boot/loader/entries/testing.conf"
# Chave, firewall e senha aleatoria apenas na copia de teste, nunca no rootfs.
install -d -m 700 "$test_root/root/.ssh"
install -m 600 /root/.ssh/authorized_keys "$test_root/root/.ssh/authorized_keys"
install -d "$test_root/etc/ssh/sshd_config.d" "$test_root/etc/NetworkManager/conf.d"
printf 'PermitRootLogin prohibit-password\nPasswordAuthentication no\n' > "$test_root/etc/ssh/sshd_config.d/10-test.conf"
sed -i '/ct state established,related accept/a\        tcp dport 22 accept' "$test_root/etc/nftables/rules/main.nft"
printf '[global-dns-domain-*]\nservers=1.1.1.1,9.9.9.9\n' > "$test_root/etc/NetworkManager/conf.d/20-vm-dns.conf"
chroot "$test_root" /bin/bash -c 'usermod -p "$(openssl passwd -6 "$(openssl rand -base64 32)")" root'
systemctl --root="$test_root" enable sshd.service
sync
printf 'Testing preparada: root=%s esp=%s kernel=%s\n' "$rootid" "$espid" "$version"
