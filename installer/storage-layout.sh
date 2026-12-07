#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'Erro de armazenamento: %s\n' "$1" >&2
    exit 1
}

[[ $# == 2 || ( $# == 4 && $1 == apply ) ]] ||
    fail "Uso: ${0##*/} {inspect|plan|apply} /dev/disk/by-id/IDENTIFICADOR"
mode=$1
link=$2
[[ $mode == inspect || $mode == plan || $mode == apply ]] || fail 'Informe inspect, plan ou apply.'
[[ $EUID == 0 ]] || fail 'Execute como root.'
[[ $link =~ ^/dev/disk/by-id/[^/[:cntrl:]]+$ ]] ||
    fail 'Informe o disco inteiro por /dev/disk/by-id/IDENTIFICADOR.'
lock=/run/prata-storage-layout.lock
if [[ $mode == apply ]]; then
    if [[ $# == 4 ]]; then
        [[ /proc/self/fd/9 -ef $lock ]] || fail 'Descritor do bloqueio de instalação inválido.'
    else
        exec 9>>"$lock"
    fi
    flock -n 9 || fail 'Outra operação de instalação está em execução.'
fi
[[ -L $link ]] || fail "Identificador inexistente ou sem link simbólico: $link. Confira com ls -l /dev/disk/by-id/."
disk=$(readlink -e -- "$link") || fail "Não foi possível resolver o link $link."
size=$(blockdev --getsize64 "$disk") || fail "Não foi possível consultar a capacidade de $disk."
sequence=$(blockdev --getdiskseq "$disk") || fail "Não foi possível consultar a sequência de $disk."
[[ $sequence =~ ^[1-9][0-9]*$ ]] || fail "Sequência inválida para $disk."
[[ $size -ge 8589934592 ]] || fail "O disco $disk tem $size bytes. O mínimo é 8 GiB."
if [[ $# == 4 && ( $3 != "$size" || $4 != "$sequence" ) ]]; then
    fail 'A identidade do disco mudou desde a pré-verificação.'
fi
check_empty() {
    local target current_size current_sequence type layout signatures mounts swaps
    target=$(readlink -e -- "$link") || fail "Não foi possível resolver o link $link."
    [[ $target == "$disk" ]] || fail "O destino do link $link mudou."
    current_size=$(blockdev --getsize64 "$disk") ||
        fail "Não foi possível consultar a capacidade de $disk."
    [[ $current_size == "$size" ]] || fail "A capacidade de $disk mudou."
    current_sequence=$(blockdev --getdiskseq "$disk") || fail "Não foi possível revalidar a sequência de $disk."
    [[ $current_sequence == "$sequence" ]] || fail "A sequência de $disk mudou."
    [[ $(blockdev --getro "$disk") == 0 ]] || fail "O disco $disk está em modo somente leitura ou inacessível."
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
if [[ $mode == inspect ]]; then
    printf 'PRATA_DISK_V1\t%s\t%s\n' "$size" "$sequence"
    exit 0
fi
printf 'Disco vazio: %s (%s), %s bytes\n' "$link" "$disk" "$size"
lsblk -d -o NAME,MODEL,SERIAL,WWN "$disk"
printf '%s\n' 'GPT: ESP FAT32 de 2 GiB e Btrfs no restante do disco.'
printf '%s\n' 'Subvolumes: @root @home @games @ai @render @cache @snapshots @swap'
[[ $mode == apply ]] || exit 0

for cmd in sgdisk mkfs.fat mkfs.btrfs udevadm btrfs chattr wipefs; do
    command -v "$cmd" >/dev/null
done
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
# The executor uses umask 077. Set system mountpoint modes explicitly.
chmod 0755 "$top/@root" "$top/@home" "$top/@games" "$top/@ai" \
    "$top/@render" "$top/@cache"
chmod 0700 "$top/@snapshots" "$top/@swap"
chattr +C "$top/@swap"
sync
lsblk -o PATH,PARTUUID,UUID,FSTYPE "$disk"
