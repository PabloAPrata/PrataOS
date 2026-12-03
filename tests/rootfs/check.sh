#!/usr/bin/env bash
# Verifica o rootfs em chroot e desmonta as interfaces temporarias.
set -euo pipefail
root=/var/lib/gentoo-performance/rootfs/zen3
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x "$root/bin/bash" ]]
for d in proc sys dev; do
  mountpoint -q "$root/$d" && { echo "$root/$d ja montado" >&2; exit 1; }
done
cleanup() {
  rm -f "$root/tmp/gentoo-toolchain-check.c" "$root/tmp/gentoo-toolchain-check32" "$root/tmp/gentoo-toolchain-check64"
  for d in dev sys proc; do
    if mountpoint -q "$root/$d"; then umount -R "$root/$d" || echo "Falha ao desmontar $root/$d" >&2; fi
  done
}
trap cleanup EXIT
mount -t proc proc "$root/proc"
mount --rbind /sys "$root/sys"; mount --make-rslave "$root/sys"
mount --rbind /dev "$root/dev"; mount --make-rslave "$root/dev"
printf 'int main(void) { return 0; }\n' > "$root/tmp/gentoo-toolchain-check.c"
chroot "$root" /bin/bash -c 'set -e; source /etc/profile; eselect profile show; locale-gen; gcc -march=znver3 -m32 /tmp/gentoo-toolchain-check.c -o /tmp/gentoo-toolchain-check32; /tmp/gentoo-toolchain-check32; gcc -march=znver3 -m64 /tmp/gentoo-toolchain-check.c -o /tmp/gentoo-toolchain-check64; /tmp/gentoo-toolchain-check64; echo "Toolchain 32/64 bits: OK"; emerge --pretend --verbose --update --deep --newuse @world; emerge --pretend --verbose net-misc/networkmanager sys-fs/btrfs-progs'
