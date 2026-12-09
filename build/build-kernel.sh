#!/usr/bin/env bash
set -euo pipefail

# Run inside the Gentoo Builder as root, from a copy of the project.
if [[ -n ${run:-} ]]; then exec bash "$(dirname -- "$0")/personal-kernel.sh" "$@"; fi
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/build/boot-splash.sh"
work=/var/lib/gentoo-performance/kernel
version=6.18.65
dist_release=$version-gentoo-dist-bin
dist_source=/usr/src/linux-$dist_release
source=/usr/src/linux-$version-gentoo
firmware_version=20261019
nvidia_version=595.112.07
repo=/var/db/repos/gentoo
variant=${1:?Informe k0, k1 ou k2}
case "$variant" in
    k0) release=$dist_release; drivers='mptspi vmw_pvscsi ahci usb-storage uas xhci_pci' ;;
    k1) fragment=virtual; drivers='mptspi vmw_pvscsi ahci vmwgfx' ;;
    k2) fragment=physical; drivers='usb-storage uas xhci_pci' ;;
    *) echo "Variante inválida: $variant" >&2; exit 2 ;;
esac

[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
prata_splash_require_builder "$project"
locked_commit=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' \
    "$project/manifests/gentoo-repository.lock")
read -r repo_commit _ < "$repo/metadata/timestamp.commit"
[[ -n $locked_commit && $locked_commit == "$repo_commit" ]]
[[ -s $dist_source/.config ]]
mkdir -p "$work/releases"
exec 9>"$work/$variant.lock"
flock -n 9
stage=$(mktemp -d "$work/$variant.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
payload=$stage/payload
mkdir -p "$payload/boot" "$payload/usr/lib/modules" "$stage/dracut.conf.d"

if [[ $variant == k0 ]]; then
    install -m644 "$dist_source/arch/x86/boot/bzImage" "$payload/boot/vmlinuz"
    install -m644 "$dist_source/.config" "$payload/config"
    cp -a "/usr/lib/modules/$release" "$payload/usr/lib/modules/"
else
    [[ -f $source/Makefile ]]
    obj=$work/obj-$variant
    mkdir -p "$obj"
    kbuild=(make -C "$source" O="$obj" ARCH=x86 KBUILD_BUILD_USER=prata KBUILD_BUILD_HOST=builder)
    KCONFIG_CONFIG="$obj/.config" "$source/scripts/kconfig/merge_config.sh" -m -O "$obj" \
        "$dist_source/.config" "$project/config/kernel/common.config" \
        "$project/config/kernel/$fragment.config"
    "${kbuild[@]}" olddefconfig
    for config in "$project/config/kernel/common.config" "$project/config/kernel/$fragment.config"; do
        while IFS= read -r setting; do
            [[ $setting == CONFIG_*=* ]] || continue
            expected=$setting
            if [[ $setting == *=n ]]; then
                symbol=${setting%=n}
                if ! grep -Eq "^${symbol}=[ym]$" "$obj/.config"; then continue; fi
            elif grep -Fxq "$expected" "$obj/.config"; then
                continue
            fi
            echo "Configuração ausente: $expected" >&2
            exit 1
        done < "$config"
    done
    release=$("${kbuild[@]}" -s kernelrelease)
    [[ $release == "$version-gentoo-prata-$variant" ]]
    "${kbuild[@]}" -j"${JOBS:-12}" bzImage modules
    "${kbuild[@]}" INSTALL_MOD_PATH="$payload/usr" INSTALL_MOD_STRIP=1 modules_install
    # On Gentoo, install the Kbuild lib/modules tree under /usr/lib/modules.
    install -m644 "$obj/arch/x86/boot/bzImage" "$payload/boot/vmlinuz"
    install -m644 "$obj/.config" "$payload/config"
fi

module_dir=$payload/usr/lib/modules/$release
[[ -f $module_dir/modules.order ]]
rm -f -- "$module_dir"/{build,source,config,System.map,vmlinuz}

if [[ $variant == k2 ]]; then
    grep -Fxq 'CONFIG_DRM_TTM_HELPER=m' "$obj/.config"
    distfiles=$(portageq envvar DISTDIR)
    firmware=$stage/firmware
    nvidia_archive=$distfiles/NVIDIA-Linux-x86_64-$nvidia_version.run
    nvidia_source=NVIDIA-kernel-module-source-$nvidia_version.tar.xz
    linux_firmware=linux-firmware-$firmware_version
    for input in "$linux_firmware.tar.xz" "$nvidia_source" "$(basename "$nvidia_archive")"; do
        hash=$(awk -v name="$input" '$2 == name && $6 == "SHA512" {print $7}' \
            "$repo/sys-kernel/linux-firmware/Manifest" "$repo/x11-drivers/nvidia-drivers/Manifest")
        [[ $hash =~ ^[[:xdigit:]]{128}$ ]]
        printf '%s  %s\n' "$hash" "$distfiles/$input" | sha512sum -c -
    done
    mkdir "$firmware"
    tar -xJf "$distfiles/$linux_firmware.tar.xz" -C "$firmware" --strip-components=1 --wildcards \
        "$linux_firmware/amd-ucode/*" "$linux_firmware/rtl_nic/rtl8168*.fw" \
        "$linux_firmware/intel/iwlwifi/iwlwifi-3168-29.ucode" "$linux_firmware/intel/ibt-11-5.*" \
        "$linux_firmware/LICENSES/LICENSE.amd-ucode" "$linux_firmware/LICENSES/LICENCE.iwlwifi_firmware" \
        "$linux_firmware/LICENSES/LICENCE.rtlwifi_firmware.txt" "$linux_firmware/LICENSES/LICENSE.intel" \
        "$linux_firmware/WHENCE"
    ln -s intel/iwlwifi/iwlwifi-3168-29.ucode "$firmware/iwlwifi-3168-29.ucode"
    sh "$nvidia_archive" --extract-only --target "$stage/nvidia-driver" > "$stage/nvidia-extract.log"
    gsp_dir=$firmware/nvidia/$nvidia_version
    install -D -t "$gsp_dir" "$stage/nvidia-driver"/firmware/gsp_{ga10x,tu10x}.bin
    install -m644 "$stage/nvidia-driver/LICENSE" "$gsp_dir/LICENSE"
    grep -Fq 'GeForce RTX 5060 Ti' "$stage/nvidia-driver/supported-gpus/supported-gpus.json"
    nvidia=$stage/NVIDIA-kernel-module-source-$nvidia_version
    tar -xJf "$distfiles/$nvidia_source" -C "$stage"
    make -C "$nvidia" -j"${JOBS:-12}" ARCH=x86_64 SYSSRC="$source" SYSOUT="$obj" modules
    install -D -t "$module_dir/updates/nvidia" "$nvidia"/kernel-open/nvidia{,-drm,-modeset,-peermem,-uvm}.ko
    for module in "$module_dir"/updates/nvidia/*.ko; do
        [[ $(modinfo -F vermagic "$module") == "$release "* ]]
        [[ $(modinfo -F version "$module") == "$nvidia_version" ]]
    done
    cp -a "$firmware" "$payload/usr/lib/"
    microcode=(--early-microcode --fwdir "$firmware")
else
    microcode=(--no-early-microcode)
fi

# depmod expects lib/modules relative to the base directory.
depmod -b "$payload/usr" "$release"
dracut --conf /dev/null --confdir "$stage/dracut.conf.d" --no-hostonly --no-hostonly-cmdline \
    --reproducible --kmoddir "$module_dir" --add 'bash btrfs plymouth' --filesystems 'btrfs ext4 vfat' \
    --add-drivers "$drivers" "${microcode[@]}" "$payload/boot/initramfs.img" "$release"
prata_splash_check_initramfs "$payload/boot/initramfs.img"
lsinitrd "$payload/boot/initramfs.img" > "$payload/initramfs.list"
if [[ $variant == k2 ]]; then
    grep -q 'kernel/x86/microcode/AuthenticAMD.bin' "$payload/initramfs.list"
fi
if grep -Eq 'etc/cmdline.d/[^[:space:]]+|etc/ssh/ssh_host_|etc/crypttab' "$payload/initramfs.list" ||
    awk '$NF == "etc/machine-id" && $5 != 0 { found=1 } END { exit !found }' "$payload/initramfs.list"; then
    echo "Arquivo específico da Builder encontrado no initramfs $variant" >&2
    exit 1
fi
printf 'variant=%s\nrelease=%s\ngentoo=%s\n' "$variant" "$release" "$repo_commit" > "$payload/manifest"
if [[ $variant != k0 ]]; then
    gcc --version | sed -n '1p' >> "$payload/manifest"
fi
if [[ $variant == k2 ]]; then
    printf 'nvidia_open=%s\nlinux_firmware=%s\n' "$nvidia_version" "$firmware_version" >> "$payload/manifest"
fi
(
    cd "$payload"
    sha256sum boot/vmlinuz boot/initramfs.img config manifest > SHA256SUMS
)
tar -C "$payload" -cf - . | zstd -T2 -q -o "$stage/$variant.tar.zst"
mv -f -- "$stage/$variant.tar.zst" "$work/releases/$variant.tar.zst"
