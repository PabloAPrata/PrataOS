#!/usr/bin/env bash
set -euo pipefail
source boot/secure-boot.sh
edition=${1:?}
case "$edition" in live|recovery) ;; *) exit 2 ;; esac
run=$(realpath -e -- "${run:?Informe o diretório do RUN para gerar a mídia}")
export run
build_root=$(realpath -e -- "${BUILD_ROOT:?Informe BUILD_ROOT para validar a chave EFI}")
[[ $build_root != / && $run == "$build_root/"* ]] ||
    die 'O RUN precisa estar dentro de BUILD_ROOT.'
root=$run/roots/$edition
inputs=$run/inputs
mode=$(cat "$inputs/secure-boot")
if [[ $mode == signed ]]; then
    key=$(private_key "${SB_EFI_KEY:?Informe SB_EFI_KEY}" "$build_root")
fi
label=PRATA_${edition^^}
tree=$run/media/$edition
work=$run/media/secure-$edition
mkdir -p "$tree/LiveOS" "$work"
release=$(cat "$run/kernel/k0.release")
# Finalize the root hash before placing it in the UKI command line.
mksquashfs "$root" "$tree/LiveOS/squashfs.img" -noappend -comp zstd -processors 4
veritysetup format "$tree/LiveOS/squashfs.img" "$tree/LiveOS/squashfs.verity" > "$work/verity.txt"
hash=$(sed -n 's/^Root hash:[[:space:]]*//p' "$work/verity.txt")
[[ $hash =~ ^[a-f0-9]{64}$ ]]
veritysetup verify "$tree/LiveOS/squashfs.img" "$tree/LiveOS/squashfs.verity" "$hash"
cp -a config/dracut/95prata-verity "$root/usr/lib/dracut/modules.d/"
bash build/personal-dracut.sh "$root" --force --no-hostonly --no-hostonly-cmdline \
    --early-microcode --compress zstd --add 'prata-verity btrfs' \
    --add-drivers 'isofs squashfs loop overlay sr_mod ahci usb-storage uas xhci_pci' \
    --kver "$release" /boot/prata-secure-initramfs.img
lsinitrd "$root/boot/prata-secure-initramfs.img" > "$work/initrd.list"
grep -Eq '/(sbin|bin)/prata-dmsquash-original$' "$work/initrd.list"
hook=$(awk '$NF ~ /^(usr\/)?s?bin\/dmsquash-live-root$/ {print $NF; ++n} END{exit n!=1}' "$work/initrd.list")
lsinitrd -f "$hook" "$root/boot/prata-secure-initramfs.img" |
    cmp - config/dracut/95prata-verity/prata-live-root.sh
ventoy=$(awk '$NF ~ /^(usr\/)?s?bin\/prata-ventoy$/ {print $NF; ++n} END{exit n!=1}' "$work/initrd.list")
lsinitrd -f "$ventoy" "$root/boot/prata-secure-initramfs.img" |
    cmp - config/dracut/95prata-verity/prata-ventoy.sh
grep -Eq '/hooks/initqueue/settled/90-prata-ventoy-settled.sh$' "$work/initrd.list"
grep -Fq veritysetup "$work/initrd.list"
cmdline="root=live:CDLABEL=$label rd.live.image rd.live.overlay.overlayfs=1 ro"
cmdline+=" prata.verity=$hash module.sig_enforce=1 lockdown=integrity rd.shell=0 rd.emergency=halt"
build_uki "$inputs/sb-stub.efi" "$root/boot/vmlinuz-$release" "$root/boot/prata-secure-initramfs.img" \
    "$release" "$cmdline" "$work/unsigned.efi" "${2:-}"
refind_files=()
if [[ $mode == signed ]]; then
    sign_efi "$inputs/sb-efi.pem" "$key" "$work/unsigned.efi" "$work/BOOTX64.EFI"
else
    install -m644 "$inputs/sb-refind.efi" "$work/BOOTX64.EFI"
    cat > "$work/refind.conf" <<CONF
timeout 5
scanfor manual
menuentry "PrataOS ${edition^} (K0)" {
    loader /EFI/BOOT/prataos.efi
}
CONF
    refind_files=("$work/unsigned.efi" "$work/refind.conf")
fi
printf 'PrataOS ISO discovery uses the Ventoy EFI parameters.\n' > "$tree/ventoy.dat"
bash build/pack-secure-iso.sh "$tree" "$label" "$work/BOOTX64.EFI" \
    "$run/output/prata-personal-$edition.iso" "${refind_files[@]}"
