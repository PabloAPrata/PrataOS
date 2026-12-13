#!/usr/bin/env bash
# Run the pinned Portage queue on an authenticated Live with a disposable overlay.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../tests/personal/candidate-common.sh"
check_destination
[[ $# == 1 || ( $# == 2 && $2 == --build-approved ) ]] ||
    fail 'Uso: run-recovered-calamares.sh INSUMOS [--build-approved]'
[[ -d $1/portage-insumos ]] || fail 'O pacote de transporte não contém portage-insumos.'
project=$(realpath -e -- "$ops/../..")
export project
cd -- "$project"
source boot/secure-boot.sh
source build/uki-sections.sh
source config/dracut/95prata-verity/prata-live-root.sh
source build/repack-installer-source.sh
source build/repack-recovered-target.sh
inputs=$(realpath -e -- "$1")
prata_recovered_inputs fc47a513f623.RIUBwCTb "$inputs"

run=$(mktemp -d "$destination/prata-calamares-live.XXXXXXXX")
export run
mkdir -p "$run"/{iso,lower,upper,work,roots/live}
export PRATA_BUILD_SOURCE="$inputs" PRATA_BUILD_MODE="${2:-}"
unshare --mount --net --propagation private bash -euo pipefail -c '
    root=$run/roots/live
    mapper=prata-calamares-${run##*.}
    cleanup() {
        for mountpoint in "$root/mnt/prata-out" "$root/mnt/prata-inputs" "$root" "$run/lower"; do
            if mountpoint -q "$mountpoint"; then umount -- "$mountpoint" || return 1; fi
        done
        if [[ -e /dev/mapper/$mapper ]]; then veritysetup close "$mapper" || return 1; fi
        if mountpoint -q "$run/iso"; then umount -- "$run/iso" || return 1; fi
        rm -rf -- "$run"
    }
    trap cleanup EXIT
    mount -t iso9660 -o loop,ro,nodev,nosuid,noexec "$PRATA_BUILD_SOURCE/prata-personal-live.iso" "$run/iso"
    mcopy -i "$run/iso/boot/efi.img" ::/EFI/BOOT/BOOTX64.EFI "$run/uki"
    source boot/secure-boot.sh
    source build/uki-sections.sh
    source config/dracut/95prata-verity/prata-live-root.sh
    source build/repack-installer-source.sh
    verify_efi "$PRATA_BUILD_SOURCE/original-efi.pem" "$run/uki"
    prata_dump_uki_sections "$run/uki" "$run" ".cmdline=$run/cmdline"
    params=$(prata_read_uki_live_parameters "$run/cmdline")
    read -r label hash <<< "$params"
    [[ $label == PRATA_LIVE ]]
    veritysetup open "$run/iso/LiveOS/squashfs.img" "$mapper" "$run/iso/LiveOS/squashfs.verity" "$hash"
    mount -t squashfs -o ro "/dev/mapper/$mapper" "$run/lower"
    chmod --reference="$run/lower" "$run/upper"
    mount -t overlay overlay -o "lowerdir=$run/lower,upperdir=$run/upper,workdir=$run/work" "$root"
    mkdir -p "$root/mnt/prata-inputs" "$root/mnt/prata-out"
    mount --bind "$PRATA_BUILD_SOURCE/portage-insumos" "$root/mnt/prata-inputs"
    mount -o remount,bind,ro,nodev,nosuid "$root/mnt/prata-inputs"
    args=()
    if [[ $PRATA_BUILD_MODE == --build-approved ]]; then
        seed=$(mktemp -d "${run%/*}/prata-calamares-seed.XXXXXXXX")
        mount --bind "$seed" "$root/mnt/prata-out"
        args=(--build-approved /mnt/prata-out)
        printf "PRATA_CALAMARES_SEED=%s\n" "$seed"
    fi
    install -Dm755 build/plan-recovered-calamares.sh "$root/var/tmp/prata-plan-calamares.sh"
    bash build/personal-chroot.sh offline "$root" bash /var/tmp/prata-plan-calamares.sh /mnt/prata-inputs "${args[@]}"
'
