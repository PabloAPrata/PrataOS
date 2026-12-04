#!/usr/bin/env bash
set -euo pipefail
umask 077

[[ $# == 4 && $EUID == 0 ]]
mode=$1
root_link=$2
esp_link=$3
name=$4
[[ $mode == checkpoint || $mode == restore ]]
[[ $root_link =~ ^/dev/disk/by-partuuid/[[:xdigit:]-]+$ ]]
[[ $esp_link =~ ^/dev/disk/by-partuuid/[[:xdigit:]-]+$ ]]
[[ $name =~ ^[[:alnum:]][[:alnum:]_.-]{0,63}$ ]]
root=$(readlink -e "$root_link")
esp=$(readlink -e "$esp_link")
[[ $(lsblk -dnro TYPE "$root") == part && $(lsblk -dnro TYPE "$esp") == part ]]
[[ $(lsblk -dnro PKNAME "$root") == "$(lsblk -dnro PKNAME "$esp")" ]]
[[ $(blkid -s LABEL -o value "$root") == prata-root && $(blkid -s TYPE -o value "$root") == btrfs ]]
[[ $(blkid -s LABEL -o value "$esp") == PRATA_ESP && $(blkid -s TYPE -o value "$esp") == vfat ]]
uuid=$(blkid -s UUID -o value "$root")
partuuid=$(blkid -s PARTUUID -o value "$esp")
[[ $uuid =~ ^[[:xdigit:]-]+$ && $partuuid =~ ^[[:xdigit:]-]+$ ]]
printf 'Rootfs %s (UUID %s), ESP dedicada %s (PARTUUID %s), ponto %s.\n' \
    "$root_link" "$uuid" "$esp_link" "$partuuid" "$name"
exec 9>/run/prata-storage-recovery.lock
flock -n 9
work=$(mktemp -d /run/prata-recovery.XXXXXX)
top=$work/top
esp_mount=$work/esp
mkdir "$top" "$esp_mount"
cleanup() {
    for path in "$esp_mount" "$top"; do
        if mountpoint -q "$path"; then umount "$path" || return; fi
    done
    rmdir "$esp_mount" "$top" "$work"
}
trap cleanup EXIT
record=$top/@snapshots/$name

confirm() {
    local answer
    printf 'Digite exatamente: %s\n' "$1"
    IFS= read -r answer
    [[ $answer == "$1" ]]
}

check_pair() {
    [[ $(readlink -e "$root_link") == "$root" && $(readlink -e "$esp_link") == "$esp" ]]
    [[ $(blkid -s UUID -o value "$root") == "$uuid" ]]
    [[ $(blkid -s PARTUUID -o value "$esp") == "$partuuid" ]]
}

check_boot() {
    local tree=$1 root_tree=$2 entry=$3 release=$4 linux initrd boot_dir
    [[ $entry =~ ^[[:alnum:]_.-]+\.conf$ && $release =~ ^[[:alnum:]_.+-]+$ ]]
    [[ $(awk '$1=="default" { print $2 }' "$tree/loader/loader.conf") == "$entry" ]]
    local bls=$tree/loader/entries/$entry
    [[ $(awk '$1=="version" { print $2 }' "$bls") == "$release" ]]
    awk -v root="root=UUID=$uuid" '
        $1=="options" {
            for (i=2; i<=NF; i++) {
                if ($i==root) uuid=1
                if ($i=="rootflags=subvol=/@root" || $i=="rootflags=subvol=@root") subvol=1
            }
        }
        END { exit !(uuid && subvol) }
    ' "$bls"
    linux=$(awk '$1=="linux" { print $2 }' "$bls")
    initrd=$(awk '$1=="initrd" { print $2 }' "$bls")
    [[ $linux =~ ^/prata/[^/]+/[^/]+/vmlinuz$ && $linux != *..* ]]
    boot_dir=$tree${linux%/*}
    [[ $initrd == "${linux%/*}/initramfs.img" ]]
    LC_ALL=C file -b "$tree$linux" | grep -F "version $release " >/dev/null
    (cd "$boot_dir"; sha256sum --status --strict -c "$root_tree/usr/lib/prata/boot/$release.sha256")
    [[ -s $tree/EFI/BOOT/BOOTX64.EFI ]]
    [[ -s $root_tree/usr/lib/modules/$release/modules.order ]]
}

if [[ $mode == checkpoint ]]; then
    [[ $(findmnt -nro FSROOT --mountpoint /) == /@root ]]
    [[ $(findmnt -nro UUID --mountpoint /) == "$uuid" ]]
    [[ $(findmnt -nro MAJ:MIN --mountpoint /boot) == "$(lsblk -dnro MAJ:MIN "$esp" | xargs)" ]]
    release=$(uname -r)
    entry=$(LC_ALL=C bootctl list --no-pager | awk '
        $1=="title:" { active=/\(selected\)/ }
        active && $1=="id:" { print $2; active=0 }
    ')
    check_boot /boot / "$entry" "$release"
    printf 'Criar snapshot somente leitura de @root e arquivar a ESP em @snapshots/%s.\n' "$name"
    confirm "SALVAR $name $uuid"
    check_pair
    mount -o subvolid=5 "$root" "$top"
    [[ ! -e $record ]]
    pending=$(mktemp -d "$top/@snapshots/.pending-$name.XXXXXX")
    mkdir "$pending/esp"
    cp -r /boot/. "$pending/esp/"
    (cd "$pending/esp"; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) > "$pending/esp.sha256"
    btrfs subvolume snapshot -r / "$pending/root"
    check_boot "$pending/esp" "$pending/root" "$entry" "$release"
    printf '%s\n' "$uuid" "$partuuid" "$entry" "$release" > "$pending/manifest"
    sync -f "$top"
    mv -T "$pending" "$record"
    sync -f "$top"
    printf 'Ponto salvo: %s (%s / %s)\n' "$name" "$entry" "$release"
else
    [[ -z $(lsblk -dnro MOUNTPOINTS "$root") && -z $(lsblk -dnro MOUNTPOINTS "$esp") ]]
    mount -o ro,rescue=nologreplay,subvolid=5 "$root" "$top"
    mapfile -t manifest < "$record/manifest"
    [[ ${#manifest[@]} == 4 && ${manifest[0]} == "$uuid" && ${manifest[1]} == "$partuuid" ]]
    entry=${manifest[2]}
    release=${manifest[3]}
    [[ $(btrfs property get -ts "$record/root" ro) == ro=true ]]
    (cd "$record/esp"; sha256sum --status --strict -c ../esp.sha256)
    check_boot "$record/esp" "$record/root" "$entry" "$release"
    printf 'Substituir @root a partir de %s e sincronizar a ESP com %s (%s).\n' "$name" "$entry" "$release"
    printf '%s\n' 'O @root anterior será preservado com outro nome. Os subvolumes irmãos serão mantidos.'
    confirm "RESTAURAR $name $uuid"
    check_pair
    umount "$top"
    [[ -z $(lsblk -dnro MOUNTPOINTS "$root") && -z $(lsblk -dnro MOUNTPOINTS "$esp") ]]
    mount -o subvolid=5 "$root" "$top"
    mount -o umask=0077 "$esp" "$esp_mount"
    suffix=$(date -u +%Y%m%dT%H%M%S)-$$
    pending=$top/@root-new-$suffix
    old=$top/@root-abandoned-$suffix
    btrfs subvolume snapshot "$record/root" "$pending"
    if [[ -e $top/@root ]]; then
        btrfs subvolume show "$top/@root" >/dev/null
        mv -T "$top/@root" "$old"
    fi
    if ! mv -T "$pending" "$top/@root"; then
        if [[ -e $old ]]; then mv -T "$old" "$top/@root"; fi
        exit 1
    fi
    sync -f "$top"
    rsync -rt --delete --exclude=/loader/loader.conf "$record/esp/" "$esp_mount/"
    install -m644 "$record/esp/loader/loader.conf" "$esp_mount/loader/loader.conf.new"
    sync -f "$esp_mount"
    mv -f "$esp_mount/loader/loader.conf.new" "$esp_mount/loader/loader.conf"
    check_boot "$esp_mount" "$top/@root" "$entry" "$release"
    (cd "$esp_mount"; sha256sum --status --strict -c "$record/esp.sha256")
    sync -f "$esp_mount"
    printf 'Restaurado: %s (%s / %s)\n' "$name" "$entry" "$release"
fi
