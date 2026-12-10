#!/usr/bin/env bash
set -euo pipefail
if [[ -d /usr/share/prata/secure-boot ]]; then
    exec /usr/libexec/prata-secure-boot-install
fi
mountpoint -q /boot/efi
[[ $(findmnt -no FSTYPE --mountpoint /boot/efi) == vfat ]]
[[ $(findmnt -no FSTYPE --target /) == btrfs ]]
IFS= read -r k0 </usr/share/prata/k0.release
IFS= read -r k3 </usr/share/prata/k3.release
for release in "$k0" "$k3"; do
    [[ $release =~ ^[[:alnum:]._-]+$ && -f /boot/vmlinuz-$release && -d /usr/lib/modules/$release ]]
    args=(--no-hostonly)
    if [[ $release == "$k3" ]]; then
        args=(--hostonly --hostonly-mode sloppy)
        if modinfo -k "$release" nvidia >/dev/null 2>&1; then
            args+=(--omit-drivers nouveau --force-drivers 'nvidia nvidia_modeset nvidia_drm nvidia_uvm')
        fi
    fi
    dracut --force "${args[@]}" --no-hostonly-cmdline --early-microcode --compress zstd \
        --filesystems 'btrfs vfat' --add btrfs --kver "$release" "/boot/initramfs-$release.img"
    lsinitrd "/boot/initramfs-$release.img" > "/var/log/prata-initramfs-$release.list"
done
# The dedicated ESP was formatted by prata-storage. NVRAM stays operator-managed.
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=PrataOS --no-nvram --removable
grub-mkconfig -o /boot/grub/grub.cfg
grub-script-check /boot/grub/grub.cfg
for release in "$k0" "$k3"; do
    grep -Fq "vmlinuz-$release" /boot/grub/grub.cfg
done
