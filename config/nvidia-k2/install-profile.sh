#!/usr/bin/env bash
set -euo pipefail

profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
root=${1:?Informe o rootfs}
portage=${root%/}/etc/portage
[[ -f $portage/make.conf ]]
install -m644 "$profile/graphics.conf" "$portage/nvidia-k2.conf"
source_line='source /etc/portage/nvidia-k2.conf'
if ! grep -Fxq "$source_line" "$portage/make.conf"; then
    printf '\n%s\n' "$source_line" >> "$portage/make.conf"
fi
install -D -m644 "$profile/package.use" "$portage/package.use/prata-nvidia-k2"
install -D -m644 "$profile/package.license" "$portage/package.license/prata-nvidia-k2"
install -D -m644 "$profile/package.mask" "$portage/package.mask/prata-nvidia-k2"
install -D -m644 "$profile/modprobe.conf" "${root%/}/etc/modprobe.d/90-prata-nvidia-k2.conf"
