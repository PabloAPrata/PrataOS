#!/usr/bin/env bash
# Explicit preparation of the Gentoo Builder, not an end-user post-install step.
set -euo pipefail
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/build/boot-splash.sh"
locked=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' "$project/manifests/gentoo-repository.lock")
read -r actual _ < /var/db/repos/gentoo/metadata/timestamp.commit
[[ -n $locked && $actual == "$locked" ]]
prata_splash_policy "$project" /
emerge --ask --getbinpkg=n --newuse sys-boot/plymouth media-fonts/dejavu
prata_splash_install_theme "$project" /
prata_splash_require_builder "$project"
