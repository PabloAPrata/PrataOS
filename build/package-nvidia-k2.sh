#!/usr/bin/env bash
set -euo pipefail

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
work=${PRATA_NVIDIA_WORK:-/var/lib/gentoo-performance/nvidia-k2}
archive=nvidia-k2-595.112.07.tar
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
exec 9>"$work/userspace.lock"
flock -n 9
stage=$(mktemp -d "$work/package.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
bundle=$stage/nvidia-k2
mkdir "$bundle"
cp -a --reflink=always "$work/binpkgs" "$work/k2-nvidia.tar.zst" "$bundle/"
cp -a "$project/config/nvidia-k2" "$bundle/profile"
install -m755 "$project/build/install-nvidia-k2.sh" "$bundle/install.sh"
install -m755 "$project/build/install-kernel.sh" "$bundle/install-kernel.sh"
(
    cd "$bundle"
    find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > "$stage/SHA256SUMS"
)
mv "$stage/SHA256SUMS" "$bundle/SHA256SUMS"
tar -C "$stage" -cf "$stage/$archive" nvidia-k2
mv -f -- "$stage/$archive" "$work/$archive"
