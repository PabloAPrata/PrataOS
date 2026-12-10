#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ $EUID == 0 && $# == 1 ]]
windows=$(realpath -e -- "$1")
esp=/boot/efi
[[ $windows != "$esp" && $(findmnt -nro FSTYPE --mountpoint "$windows") == vfat ]]
[[ $(findmnt -nro OPTIONS --mountpoint "$windows") =~ (^|,)ro(,|$) ]]
[[ $(findmnt -nro FSTYPE --mountpoint "$esp") == vfat ]]
partuuid=$(findmnt -nro PARTUUID --mountpoint "$windows")
[[ $partuuid =~ ^[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}$ ]]
[[ $partuuid != "$(findmnt -nro PARTUUID --mountpoint "$esp")" ]]
[[ -f $windows/EFI/Microsoft/Boot/bootmgfw.efi ]]
cfg=$esp/EFI/BOOT/refind.conf
[[ -f $cfg && -s $esp/EFI/PrataOS/k0.efi ]]
exec 9>/run/prata-uki.lock
flock 9
# Keep user edits and make it possible to change the Windows ESP on a later run.
tmp=$(mktemp "$esp/EFI/BOOT/refind.conf.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
sed '/^# BEGIN PRATA WINDOWS$/,/^# END PRATA WINDOWS$/d' "$cfg" > "$tmp"
cat >> "$tmp" <<CONF
# BEGIN PRATA WINDOWS
menuentry "Windows Boot Manager" {
    volume $partuuid
    loader /EFI/Microsoft/Boot/bootmgfw.efi
}
# END PRATA WINDOWS
CONF
sync -f "$tmp"
mv -fT -- "$tmp" "$cfg"
sync -f "$esp"
