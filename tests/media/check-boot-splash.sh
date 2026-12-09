#!/usr/bin/env bash
# Static and mocked gate checks; no root, mounts, devices or real initramfs needed.
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$project/build/boot-splash.sh"
for script in boot-splash prepare-boot-splash build-stage4 build-media build-qa-live build-kernel build-nvidia-k2-initramfs install-kernel; do
    bash -n "$project/build/$script.sh"
done
[[ $PRATA_SPLASH_ARGS == *'quiet splash'* && $PRATA_SPLASH_ARGS != *ttyS0* ]]
[[ $PRATA_SPLASH_ARGS == *' systemd.show_status=error rd.systemd.show_status=error '* ]]
grep -Fx "normal_args='$PRATA_SPLASH_ARGS'" "$project/build/install-kernel.sh"
[[ $PRATA_DIAGNOSTIC_ARGS == *'rd.plymouth=0'* && $PRATA_DIAGNOSTIC_ARGS != *'quiet splash'* ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
image=$work/fake.img
touch "$image"
fixture=$work/fixture
prata_splash_install_theme "$project" "$fixture"

lsinitrd() {
    case "$1" in
        -m) echo plymouth ;;
        --unpack)
            shift
            while [[ $1 == -f ]]; do
                if [[ $2 != "${missing:-}" ]]; then
                    install -D "$fixture/$2" "$2" || return 1
                fi
                shift 2
            done ;;
        *) echo 'usr/lib64/plymouth/script.so' ;;
    esac
}
logo=usr/share/plymouth/themes/prata/logo.png
prata_splash_check_initramfs "$project" "$image"
if missing=$logo prata_splash_check_initramfs "$project" "$image"; then
    echo 'ERRO: gate aceitou initramfs sem logo' >&2; exit 1
fi
printf 'PNG corrompido' > "$fixture/$logo"
if prata_splash_check_initramfs "$project" "$image"; then
    echo 'ERRO: gate aceitou logo corrompido no initramfs' >&2; exit 1
fi

mkdir -p "$work/source/config/plymouth"
cp -a "$project/config/plymouth/prata" "$work/source/config/plymouth/"
printf 'PNG corrompido' > "$work/source/config/plymouth/prata/track.png"
if prata_splash_install_theme "$work/source" "$work/corrupt-root"; then
    echo 'ERRO: gate aceitou PNG corrompido na origem' >&2; exit 1
fi
[[ ! -e $work/corrupt-root ]]
printf '%s\n' 'OK: sintaxe e gates simulados do splash.'
