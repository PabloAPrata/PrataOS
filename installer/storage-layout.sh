#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'Erro de armazenamento: %s\n' "$1" >&2
    exit 1
}

[[ $# == 2 ]] || fail "Uso: ${0##*/} {plan|apply} /dev/disk/by-id/IDENTIFICADOR"
mode=$1
link=$2
[[ $mode == plan || $mode == apply ]] || fail 'Informe plan ou apply.'
[[ $EUID == 0 ]] || fail 'Execute como root.'
[[ $link =~ ^/dev/disk/by-id/[^/]+$ ]] ||
    fail 'Informe o disco inteiro por /dev/disk/by-id/IDENTIFICADOR.'
[[ -L $link ]] || fail "Identificador inexistente ou sem link simbólico: $link. Confira com ls -l /dev/disk/by-id/."
disk=$(readlink -e -- "$link") || fail "Não foi possível resolver o link $link."
size=$(blockdev --getsize64 "$disk") || fail "Não foi possível consultar a capacidade de $disk."
[[ $size -ge 8589934592 ]] || fail "O disco $disk tem $size bytes. O mínimo é 8 GiB."
check_empty() {
    local target current_size type layout signatures mounts swaps
    target=$(readlink -e -- "$link") || fail "Não foi possível resolver o link $link."
    [[ $target == "$disk" ]] || fail "O destino do link $link mudou."
    current_size=$(blockdev --getsize64 "$disk") ||
        fail "Não foi possível consultar a capacidade de $disk."
    [[ $current_size == "$size" ]] || fail "A capacidade de $disk mudou."
    type=$(lsblk -dnro TYPE "$disk") || fail "Não foi possível identificar o tipo de $disk."
    [[ $type == disk ]] || fail "O alvo $disk não é um disco inteiro."
    layout=$(lsblk -nr -o TYPE "$disk") || fail "Não foi possível listar os dispositivos associados a $disk."
    [[ $layout == disk ]] || fail "O disco $disk contém partições ou dispositivos associados."
    signatures=$(wipefs --no-act --noheadings --output TYPE "$disk") ||
        fail "Não foi possível verificar as assinaturas em $disk."
    [[ -z $signatures ]] || fail "O disco $disk contém assinaturas de armazenamento."
    mounts=$(lsblk -dnro MOUNTPOINTS "$disk") || fail "Não foi possível verificar as montagens de $disk."
    [[ -z $mounts ]] || fail "O disco $disk está montado."
    swaps=$(swapon --show=NAME --noheadings --raw) || fail 'Não foi possível verificar a lista de swaps ativos.'
    [[ $'\n'$swaps$'\n' != *$'\n'"$disk"$'\n'* ]] || fail "O disco $disk está ativo como swap."
}
check_empty
printf 'Disco vazio: %s (%s), %s bytes\n' "$link" "$disk" "$size"
lsblk -d -o NAME,MODEL,SERIAL,WWN "$disk"
printf '%s\n' 'GPT: ESP FAT32 de 2 GiB e Btrfs no restante do disco.'
printf '%s\n' 'Subvolumes: @root @home @games @ai @render @cache @snapshots @swap'
[[ $mode == apply ]] || exit 0

for cmd in sgdisk mkfs.fat mkfs.btrfs udevadm btrfs chattr wipefs; do
    command -v "$cmd" >/dev/null
done
exec 9>/run/prata-storage-layout.lock
flock -n 9
token="FORMATAR ${link##*/} $size"
printf 'Digite exatamente para confirmar: %s\n' "$token"
IFS= read -r answer
[[ $answer == "$token" ]] || exit 2
check_empty
sgdisk --new=1:1MiB:+2GiB --typecode=1:ef00 --change-name=1:PRATA-ESP \
    --new=2:0:0 --typecode=2:8300 --change-name=2:PRATA-BTRFS "$disk"
blockdev --rereadpt "$disk"
udevadm settle
esp=$link-part1
btrfs_partition=$link-part2
for part in "$esp" "$btrfs_partition"; do
    [[ $(lsblk -dnro PKNAME "$part") == "${disk##*/}" ]]
done
mkfs.fat -F 32 -n PRATA_ESP "$esp"
mkfs.btrfs -L prata-root "$btrfs_partition"
top=$(mktemp -d /run/prata-layout.XXXXXX)
trap 'if mountpoint -q "$top"; then umount "$top"; fi; rmdir "$top"' EXIT
mount -o subvolid=5 "$btrfs_partition" "$top"
for name in root home games ai render cache snapshots swap; do
    btrfs subvolume create "$top/@$name"
done
chattr +C "$top/@swap"
sync
lsblk -o PATH,PARTUUID,UUID,FSTYPE "$disk"
