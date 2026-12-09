#!/usr/bin/env bash
set -euo pipefail

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/build/boot-splash.sh"
kernel_work=${PRATA_KERNEL_WORK:-/var/lib/gentoo-performance/kernel}
input=${1:-$kernel_work/releases/k2.tar.zst}
work=${PRATA_NVIDIA_WORK:-/var/lib/gentoo-performance/nvidia-k2}
kernel_manifest=${PRATA_KERNEL_MANIFEST:-$project/manifests/fase-04-kernels-sha256.txt}
release=6.18.65-gentoo-prata-k2
driver=595.112.07
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
prata_splash_require_builder "$project"
expected=$(awk '$2 == "artifacts/kernels/k2.tar.zst" {print $1}' "$kernel_manifest")
[[ $expected =~ ^[[:xdigit:]]{64}$ ]]
printf '%s  %s\n' "$expected" "$input" | sha256sum --strict -c -

mkdir -p "$work"
exec 9>"$work/initramfs.lock"
flock -n 9
stage=$(mktemp -d "$work/initramfs.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
payload=$stage/payload
mkdir -p "$payload" "$stage/dracut.conf.d" "$stage/initramfs-contents"
zstd -qdc -- "$input" | tar -xf - -C "$payload"
(cd "$payload"; sha256sum --strict -c SHA256SUMS)
grep -Fxq "release=$release" "$payload/manifest"
grep -Fxq "nvidia_open=$driver" "$payload/manifest"
modules=$payload/usr/lib/modules/$release
open_modules=$modules/updates/nvidia
firmware=$payload/usr/lib/firmware
for name in nvidia nvidia-modeset nvidia-drm nvidia-peermem nvidia-uvm; do
    module=$open_modules/$name.ko
    [[ $(modinfo -F version "$module") == "$driver" ]]
    [[ $(modinfo -F vermagic "$module") == "$release "* ]]
    printf 'module=%s version=%s vermagic=%s\n' "$name" "$driver" "$(modinfo -F vermagic "$module")"
done
depmod -b "$payload/usr" "$release"
for module in nvidia_drm nvidia_uvm nvidia_peermem; do
    modprobe --show-depends -d "$payload/usr" -S "$release" "$module"
done
mapfile -t gsp < <(modinfo -F firmware "$open_modules/nvidia.ko")
[[ ${#gsp[@]} == 2 ]]
for file in "${gsp[@]}"; do
    [[ $file == nvidia/"$driver"/gsp_*.bin && -s $firmware/$file ]]
done

profile=$project/config/nvidia-k2/modprobe.conf
image=$payload/boot/initramfs.img
dracut --force --conf /dev/null --confdir "$stage/dracut.conf.d" --no-hostonly --no-hostonly-cmdline \
    --reproducible --kmoddir "$modules" --fwdir "$firmware" --early-microcode \
    --add 'bash btrfs plymouth' --filesystems 'btrfs ext4 vfat' --add-drivers 'usb-storage uas xhci_pci' \
    --force-drivers 'nvidia nvidia_modeset nvidia_drm' \
    --include "$firmware/nvidia/$driver" "/usr/lib/firmware/nvidia/$driver" \
    --include "$profile" /etc/modprobe.d/90-prata-nvidia-k2.conf "$image" "$release"
prata_splash_check_initramfs "$project" "$image"
lsinitrd "$image" > "$payload/initramfs.list"
grep -F 'kernel/x86/microcode/AuthenticAMD.bin' "$payload/initramfs.list"
if grep -Eq 'etc/ssh/ssh_host_|etc/crypttab|etc/shadow' "$payload/initramfs.list" ||
    awk '$NF == "etc/machine-id" && $5 != 0 { found=1 } END { exit !found }' "$payload/initramfs.list"; then
    exit 1
fi
(
    cd "$stage/initramfs-contents"
    lsinitrd --unpack "$image"
    cmp "$profile" etc/modprobe.d/90-prata-nvidia-k2.conf
    for name in nvidia nvidia-modeset nvidia-drm; do
        module=$(find usr/lib/modules/"$release" -name "$name.ko*" -type f)
        [[ -n $module && $(modinfo -F version "$module") == "$driver" ]]
        [[ $(modinfo -F vermagic "$module") == "$release "* ]]
    done
    for file in "${gsp[@]}"; do
        cmp "$firmware/$file" "usr/lib/firmware/$file"
    done
)
printf 'initramfs_nvidia=%s\nsource_k2_sha256=%s\n' "$driver" "$expected" >> "$payload/manifest"
(
    cd "$payload"
    sha256sum boot/vmlinuz boot/initramfs.img config manifest > SHA256SUMS
    tar -cf - .
) | zstd -T2 -q -o "$stage/k2-nvidia.tar.zst"
mv -f -- "$stage/k2-nvidia.tar.zst" "$work/k2-nvidia.tar.zst"
