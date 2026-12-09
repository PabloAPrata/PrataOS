#!/usr/bin/env bash
set -euo pipefail

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
base=/var/lib/gentoo-performance/rootfs/zen3
work=${PRATA_NVIDIA_WORK:-/var/lib/gentoo-performance/nvidia-k2}
atom='=x11-drivers/nvidia-drivers-595.112.07-r2'
mode=${1:?Informe build ou verify}
[[ $mode == build || $mode == verify ]]
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x $base/bin/bash ]]
locked=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' "$project/manifests/gentoo-repository.lock")
read -r repo_commit _ < "$base/var/db/repos/gentoo/metadata/timestamp.commit"
[[ -n $locked && $repo_commit == "$locked" ]]

mkdir -p "$work/binpkgs"
exec 9>"$work/userspace.lock"
flock -n 9
root=$(mktemp -d "$work/$mode.XXXXXX")
cleanup() {
    for dir in var/cache/nvidia-k2-binpkgs var/cache/distfiles dev sys proc; do
        if mountpoint -q "$root/$dir"; then umount -R "$root/$dir" || return; fi
    done
    rm -rf -- "$root"
}
trap cleanup EXIT
cp -a --reflink=always "$base/." "$root/"

bash "$project/config/nvidia-k2/install-profile.sh" "$root"

mount -t proc proc "$root/proc"
mount -t sysfs -o ro sysfs "$root/sys"
mount --rbind /dev "$root/dev"
mount --make-rslave "$root/dev"
install -d "$root/var/cache/nvidia-k2-binpkgs"
mount --bind "$work/binpkgs" "$root/var/cache/nvidia-k2-binpkgs"
portage=(chroot "$root" env PKGDIR=/var/cache/nvidia-k2-binpkgs MAKEOPTS=-j8)
options=(--getbinpkg=n --binpkg-respect-use=y --oneshot)
if [[ $mode == build ]]; then
    distfiles=$(portageq envvar DISTDIR)
    mount --bind "$distfiles" "$root/var/cache/distfiles"
    rm -f "$root/etc/resolv.conf"
    printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > "$root/etc/resolv.conf"
    "${portage[@]}" emerge --pretend --verbose "${options[@]}" "$atom"
    "${portage[@]}" emerge --usepkg --buildpkg --quiet-build=y "${options[@]}" "$atom"
else
    unshare --net -- "${portage[@]}" emerge --usepkgonly "${options[@]}" "$atom"
    bash "$project/tests/graphics/check-nvidia-k2-userspace.sh" "$root"
    release=6.18.65-gentoo-prata-k2
    firmware=nvidia/595.112.07
    [[ ! -e $root/usr/lib/modules/$release && ! -e $root/usr/lib/firmware/$firmware ]]
    zstd -qdc "$work/k2-nvidia.tar.zst" | tar -xf - -C "$root" ./usr/lib/modules ./usr/lib/firmware
    for module in nvidia_drm nvidia_uvm nvidia_peermem; do
        chroot "$root" modprobe --show-depends -S "$release" "$module"
    done
    while IFS= read -r file; do
        test -s "$root/usr/lib/firmware/$file"
    done < <(chroot "$root" modinfo -k "$release" -F firmware nvidia)
fi
