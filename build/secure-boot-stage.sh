#!/usr/bin/env bash
set -euo pipefail
source boot/secure-boot.sh
inputs=${run:?}/inputs
target=$run/roots/target
mode=$(cat "$inputs/secure-boot")
bootdir=$target/usr/share/prata/secure-boot
install -d "$bootdir"
install -m644 "$inputs/sb-stub.efi" "$bootdir/"
if [[ $mode == signed ]]; then
    key=$(private_key "${SB_EFI_KEY:?Informe SB_EFI_KEY}" "$base")
    [[ -x $target/usr/bin/ukify && -x $target/usr/bin/sbverify ]] ||
        die "Ferramentas de atualização Secure Boot ausentes do target."
    install -m644 "$inputs"/sb-{efi,module}.pem "$bootdir/"
    install -Dm644 boot/secure-boot.sh "$target/usr/lib/prata/secure-boot.sh"
    install -Dm755 boot/module-sign.py "$target/usr/libexec/prata-module-sign"
    install -Dm755 boot/prata-ldconfig.sh "$target/usr/libexec/prata-ldconfig"
    install -Dm755 boot/configure-windows.sh "$target/usr/sbin/prata-configure-windows"
    install -Dm644 boot/refind-windows.awk "$bootdir/refind-windows.awk"
    install -Dm755 boot/update-uki.sh "$target/usr/libexec/prata-update-uki"
    install -Dm755 boot/95-prata-uki.install "$target/usr/lib/kernel/install.d/95-prata-uki.install"
    sign_efi "$bootdir/sb-efi.pem" "$key" "$inputs/sb-refind.efi" "$bootdir/refind.efi"
else
    install -m644 "$inputs/sb-refind.efi" "$bootdir/refind.efi"
fi
for name in k0 k3; do
    release=$(cat "$run/kernel/$name.release")
    initrd="$target/boot/prata-${name}-portable.img"
    drivers=()
    if [[ $name == k3 && $(cat "$inputs/nvidia-policy") == private ]]; then
        drivers=(--omit-drivers nouveau --force-drivers 'nvidia nvidia_modeset nvidia_drm nvidia_uvm')
    fi
    bash build/personal-dracut.sh "$target" --force --no-hostonly --no-hostonly-cmdline \
        --early-microcode --compress zstd --add 'btrfs systemd' \
        --install '/usr/lib/systemd/system-generators/systemd-gpt-auto-generator' \
        --kver "$release" "${drivers[@]}" "${initrd#"$target"}"
    lsinitrd "$initrd" > "$run/logs/$name-portable.list"
    grep -Fq systemd-gpt-auto-generator "$run/logs/$name-portable.list"
    build_uki "$bootdir/sb-stub.efi" "$target/boot/vmlinuz-$release" "$initrd" "$release" \
        "$(installed_cmdline "$name")" "$run/kernel/$name.unsigned.efi"
    if [[ $mode == signed ]]; then
        sign_efi "$bootdir/sb-efi.pem" "$key" "$run/kernel/$name.unsigned.efi" "$bootdir/$name.efi"
    else
        install -m644 "$run/kernel/$name.unsigned.efi" "$bootdir/$name.efi"
    fi
    rm -f -- "$initrd" "$run/kernel/$name.unsigned.efi"
done
if [[ $mode == uefi ]]; then
    (cd "$bootdir"; sha256sum refind.efi k0.efi k3.efi > SHA256SUMS)
fi
