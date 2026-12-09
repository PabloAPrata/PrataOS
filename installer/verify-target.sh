#!/usr/bin/env bash
set -euo pipefail
target=${1:?Informe o root do Calamares}
[[ $target =~ ^/tmp/calamares-root-[[:alnum:]_-]+$ ]]
[[ $(findmnt --mountpoint "$target" -no FSTYPE) == btrfs ]]
[[ $(findmnt --mountpoint "$target/boot/efi" -no FSTYPE) == vfat ]]
for mount in home var/cache var/log; do
    [[ $(findmnt --mountpoint "$target/$mount" -no FSTYPE) == btrfs ]]
done
