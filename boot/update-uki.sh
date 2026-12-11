#!/usr/bin/env bash
set -euo pipefail
umask 077
source /usr/lib/prata/secure-boot.sh
[[ $EUID == 0 ]]
release=${1:?Informe kernelrelease}
[[ $release =~ ^[[:alnum:]._-]+$ ]]
kernel=${2:?Informe a imagem do kernel}
case "$release" in
    *-gentoo-dist-bin) variant=k0 ;;
    *-gentoo-prata-k3-*) variant=k3 ;;
    *) die "Kernel sem política Secure Boot do PrataOS." ;;
esac
esp=/boot/efi
[[ $(findmnt -nro FSTYPE --mountpoint "$esp") == vfat ]]
files=/usr/share/prata/secure-boot
key=$(private_key /run/prata-signing/efi.key /usr)
cert=$files/sb-efi.pem
[[ -f $esp/EFI/PrataOS/$variant.efi ]]
exec 9>/run/prata-uki.lock
flock 9
work=$(mktemp -d /var/tmp/prata-uki.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
modules=/usr/lib/modules/$release
args=(--no-hostonly)
if [[ $variant == k3 ]]; then
    args=(--hostonly --hostonly-mode sloppy)
    module_key=$(private_key /run/prata-signing/module.key /usr)
    /usr/libexec/prata-module-sign "$modules" "$files/sb-module.pem" \
        --key "$module_key" --sign-file /run/prata-signing/sign-file
    depmod "$release"
    if modinfo -k "$release" nvidia >/dev/null 2>&1; then
        args+=(--omit-drivers nouveau --force-drivers 'nvidia nvidia_modeset nvidia_drm nvidia_uvm')
    fi
fi
DRACUT_LDCONFIG=/usr/libexec/prata-ldconfig dracut \
    --force --no-hostonly-cmdline --early-microcode --compress zstd --add 'btrfs systemd' \
    --install '/usr/lib/systemd/system-generators/systemd-gpt-auto-generator' \
    --kver "$release" "${args[@]}" "$work/initrd" 2>&1 | tee "$work/dracut.log"
if grep -Eq 'ldconfig exited ungracefully|ldconfig: need absolute file name' "$work/dracut.log"; then
    die 'Dracut falhou ao preparar o cache de bibliotecas.'
fi
build_uki "$files/sb-stub.efi" "$kernel" "$work/initrd" "$release" "$(installed_cmdline "$variant")" "$work/unsigned.efi"
sign_efi "$cert" "$key" "$work/unsigned.efi" "$work/signed.efi"
current=$esp/EFI/PrataOS/$variant.efi
verify_efi "$cert" "$current"
install -m644 "$work/signed.efi" "$current.new"
cp -- "$current" "$current.previous.new"
sync -f "$esp"
mv -fT -- "$current.previous.new" "$current.previous.efi"
mv -fT -- "$current.new" "$current"
sync -f "$esp"
