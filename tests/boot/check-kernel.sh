#!/usr/bin/env bash
set -euo pipefail

variant=${1:?Informe k0 ou k1}
release=$(uname -r)
case "$variant:$release" in
    k0:*-gentoo-dist-bin|k1:*-gentoo-prata-k1) ;;
    *) echo "Kernel inesperado: $release ($variant)" >&2; exit 1 ;;
esac
[[ -d /sys/firmware/efi && $(ps -p 1 -o comm=) == systemd ]]
printf -v initrd 'initrd=\\prata\\%s\\%s\\initramfs.img' "$variant" "$release"
grep -Fqi "$initrd" /proc/cmdline
entry=$(LC_ALL=C bootctl list --no-pager | awk '
    $1 == "title:" { selected = /\(selected\)/ }
    selected && $1 == "id:" { print $2; selected = 0 }
')
[[ $entry == "prata-$variant.conf" ]]
printf 'entrada UEFI=%s\n' "$entry"
findmnt -no SOURCE,FSTYPE,OPTIONS --mountpoint /
if [[ $variant == k1 ]]; then
    for driver in mptspi e1000 vmwgfx; do
        test -d "/sys/module/$driver"
        printf 'driver=%s\n' "$driver"
    done
else
    [[ $(findmnt -nro FSTYPE --mountpoint /) == btrfs ]]
    uuid=$(findmnt -nro UUID --mountpoint /)
    subvolume=$(findmnt -nro FSROOT --mountpoint /)
    recovery=$(mktemp -d)
    trap 'if mountpoint -q "$recovery"; then umount "$recovery"; fi; rmdir "$recovery"' EXIT
    mount -t btrfs -o "ro,subvol=$subvolume" "UUID=$uuid" "$recovery"
    test -x "$recovery/usr/lib/systemd/systemd"
    printf 'rootfs de recuperação montado em modo somente leitura: '
    findmnt -no SOURCE,FSTYPE,VFS-OPTIONS --mountpoint "$recovery"
    findmnt -nro VFS-OPTIONS --mountpoint "$recovery" | grep -Eq '^ro(,|$)'
fi
printf 'boot UEFI validado: %s %s\n' "$variant" "$release"
