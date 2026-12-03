#!/usr/bin/env bash
# Instala a base no chroot isolado; nao executa comandos no sistema Builder.
set -euo pipefail
root=/var/lib/gentoo-performance/rootfs/zen3
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x "$root/bin/bash" ]]
for d in proc sys dev; do
  mountpoint -q "$root/$d" && { echo "Montagem preexistente: $root/$d" >&2; exit 1; }
done
[[ ! -e "$root/etc/resolv.conf.bootstrap-original" && ! -L "$root/etc/resolv.conf.bootstrap-original" ]] || { echo 'Backup de resolv.conf existente; abortando' >&2; exit 1; }
if [[ -e "$root/etc/resolv.conf" || -L "$root/etc/resolv.conf" ]]; then mv "$root/etc/resolv.conf" "$root/etc/resolv.conf.bootstrap-original"; fi
cleanup() {
  rm -f "$root/etc/resolv.conf"
  if [[ -e "$root/etc/resolv.conf.bootstrap-original" || -L "$root/etc/resolv.conf.bootstrap-original" ]]; then mv "$root/etc/resolv.conf.bootstrap-original" "$root/etc/resolv.conf"; fi
  for d in dev sys proc; do
    if mountpoint -q "$root/$d"; then umount -R "$root/$d" || echo "Falha ao desmontar $root/$d" >&2; fi
  done
}
trap cleanup EXIT
mount -t proc proc "$root/proc"
mount --rbind /sys "$root/sys"; mount --make-rslave "$root/sys"
mount --rbind /dev "$root/dev"; mount --make-rslave "$root/dev"
printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > "$root/etc/resolv.conf"
chroot "$root" emerge --pretend --newuse --getbinpkg net-misc/networkmanager net-misc/openssh sys-auth/polkit sys-fs/btrfs-progs net-firewall/nftables
if [[ ${1:-} == --install ]]; then
  chroot "$root" emerge --quiet-build=y --newuse --getbinpkg net-misc/networkmanager net-misc/openssh sys-auth/polkit sys-fs/btrfs-progs net-firewall/nftables
fi
