#!/usr/bin/env bash
# Testa Vulkan por software em 32 e 64 bits no rootfs da Builder.
set -euo pipefail
root=/var/lib/gentoo-performance/rootfs/zen3
source_file=${1:?Informe o caminho de vulkan-smoke.c na Builder}
[[ $EUID == 0 && $(hostname) == gentoo-builder && -r "$source_file" ]]
for d in proc sys dev; do mountpoint -q "$root/$d" && { echo "Montagem preexistente: $d" >&2; exit 1; }; done
cleanup() {
  rm -f "$root/tmp/vulkan-smoke.c" "$root/tmp/vulkan-smoke32" "$root/tmp/vulkan-smoke64"
  for d in dev sys proc; do if mountpoint -q "$root/$d"; then umount -R "$root/$d" || echo "Falha ao desmontar $d" >&2; fi; done
}
trap cleanup EXIT
mount -t proc proc "$root/proc"
mount --rbind /sys "$root/sys"; mount --make-rslave "$root/sys"
mount --rbind /dev "$root/dev"; mount --make-rslave "$root/dev"
install -m 644 "$source_file" "$root/tmp/vulkan-smoke.c"
chroot "$root" /bin/bash -c 'set -e; gcc -m64 /tmp/vulkan-smoke.c -lvulkan -o /tmp/vulkan-smoke64; VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json /tmp/vulkan-smoke64; gcc -m32 /tmp/vulkan-smoke.c -lvulkan -o /tmp/vulkan-smoke32; VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.i686.json /tmp/vulkan-smoke32'
