#!/usr/bin/env bash
# Static and mocked gate checks; no root, mounts, devices or real initramfs needed.
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$project/build/boot-splash.sh"
for script in boot-splash prepare-boot-splash build-stage4 build-media build-qa-live build-kernel build-nvidia-k2-initramfs install-kernel; do
    bash -n "$project/build/$script.sh"
done
[[ $PRATA_SPLASH_ARGS == *'quiet splash'* && $PRATA_SPLASH_ARGS != *ttyS0* ]]
[[ $PRATA_DIAGNOSTIC_ARGS == *'rd.plymouth=0'* && $PRATA_DIAGNOSTIC_ARGS != *'quiet splash'* ]]
lsinitrd() {
    case "$1" in
        -m) echo plymouth ;;
        -f) echo 'Theme=prata' ;;
        *)
            for f in prata.plymouth prata.script logo.png track.png fill.png; do
                [[ $f != "${MISSING:-}" ]] || continue
                echo "usr/share/plymouth/themes/prata/$f"
            done
            echo 'usr/lib64/plymouth/script.so' ;;
    esac
}
prata_splash_check_initramfs fake.img
MISSING=logo.png
if prata_splash_check_initramfs fake.img; then
    echo 'ERRO: gate aceitou initramfs sem logo' >&2; exit 1
fi
unset MISSING
printf '%s\n' 'OK: sintaxe e gates simulados do splash.'
