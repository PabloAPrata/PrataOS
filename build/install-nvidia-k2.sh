#!/usr/bin/env bash
set -euo pipefail

bundle=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
[[ $EUID == 0 && -d /sys/firmware/efi && $(findmnt -nro FSTYPE --mountpoint /) == btrfs ]]
[[ $(findmnt -nro FSTYPE --mountpoint "$(bootctl --print-esp-path)") == vfat ]]
(cd "$bundle"; sha256sum --strict -c SHA256SUMS)
bash "$bundle/profile/install-profile.sh" /
env PKGDIR="$bundle/binpkgs" emerge --usepkgonly --getbinpkg=n --binpkg-respect-use=y \
    =x11-drivers/nvidia-drivers-595.112.07-r2
bash "$bundle/install-kernel.sh" "$bundle/k2-nvidia.tar.zst"
