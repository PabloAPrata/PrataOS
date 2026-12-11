#!/usr/bin/env bash
# Read-only inventory for the Fanxiang -> Toshiba backup. No logs are written
# to either disk. The only mount is read-only in a private mount namespace.
set +x
set -euo pipefail
export LC_ALL=C
[[ $EUID == 0 && $# == 2 ]] || {
    printf 'Uso como root: %s DISCO_FANXIANG MONTAGEM_TOSHIBA\n' "$0" >&2
    exit 2
}
exec unshare --mount --propagation private bash -s -- "$@" <<'SCRIPT'
set -euo pipefail
umask 077
trim() { sed -E 's/^[[:space:]]+|[[:space:]]+$//g'; }
fail() { printf '%s\n' "$*" >&2; exit 1; }
fanxiang=$(realpath -e -- "$1")
toshiba=$(realpath -e -- "$2")
[[ $(lsblk -dn -o TYPE -- "$fanxiang" | trim) == disk &&
    $(lsblk -dn -o MODEL -- "$fanxiang" | trim) == 'Fanxiang S660 2TB' ]] ||
    fail 'O dispositivo informado não é o Fanxiang S660 de 2 TB.'
target=$(findmnt -M "$toshiba" -nro SOURCE)
[[ $target == /dev/* && -b $target ]] || fail 'Informe o ponto de montagem da partição de dados Toshiba.'
parent=$(lsblk -dn -o PKNAME -- "$target" | trim)
[[ -n $parent &&
    $(lsblk -dn -o MODEL -- "/dev/$parent" | trim) == 'TOSHIBA MQ01ABD100' &&
    $(lsblk -dn -o TRAN -- "/dev/$parent" | trim) == usb ]] ||
    fail 'O destino informado não é a partição do Toshiba USB esperado.'
[[ $(findmnt -M "$toshiba" -nro FSTYPE) =~ ^(ntfs3|fuseblk|ntfs)$ &&
    $(lsblk -dn -o FSTYPE -- "$target" | trim) == ntfs ]] ||
    fail 'O destino esperado é a partição NTFS do Toshiba.'

root_partition=${fanxiang}p3
esp=${fanxiang}p4
build_partition=${fanxiang}p5
jogos=${fanxiang}p2
[[ $(lsblk -dn -o LABEL -- "$root_partition" | trim) == PrataOS &&
    $(lsblk -dn -o LABEL -- "$build_partition" | trim) == PrataOS-Build &&
    $(lsblk -dn -o LABEL -- "$jogos" | trim) == Jogos &&
    $(lsblk -dn -o FSTYPE -- "$esp" | trim) == vfat ]] ||
    fail 'O mapa do Fanxiang diverge do esperado. Confira as partições antes de continuar.'

printf '%s\n' '=== Discos confirmados e espaço livre em bytes ==='
lsblk -b -o PATH,SIZE,FSTYPE,LABEL,MOUNTPOINTS -- "$fanxiang" "/dev/$parent"
df -B1 -T -- "$toshiba"
printf '\n=== NTFS Jogos: clusters alocados e bytes ===\n'
if info=$(ntfsinfo -m "$jogos"); then
    awk -F: '
        /Cluster Size/ && !/Allocated/ {size=$2+0}
        /Volume Size in Clusters/ {total=$2+0}
        /Free Clusters/ && !/Percent/ {free=$2+0; seen=1}
        END {
            if (!size || !total || !seen || free>total) exit 1
            printf "JOGOS_BYTES_ALOCADOS=%.0f\nJOGOS_BYTES_TOTAL=%.0f\n", (total-free)*size, total*size
        }' <<< "$info" || printf 'JOGOS_BYTES_ALOCADOS=INDETERMINADO\n'
else
    printf 'JOGOS_BYTES_ALOCADOS=INDETERMINADO\n'
fi

[[ $(findmnt -T /run -nro FSTYPE) == tmpfs ]] || fail '/run precisa estar em tmpfs.'
scratch=$(mktemp -d /run/prata-backup-audit.XXXXXXXX)
cleanup() {
    if mountpoint -q "$scratch/build"; then umount -- "$scratch/build" || return; fi
    rmdir -- "$scratch/build" "$scratch"
}
trap cleanup EXIT
mkdir "$scratch/build"
mount -t btrfs -o ro,nologreplay,nosuid,nodev,noexec,subvolid=5 -- "$build_partition" "$scratch/build"
printf '\n=== Btrfs: alocação reportada pelo filesystem ===\n'
df -B1 -T -- / "$scratch/build" /boot/efi
printf '\n=== Subvolumes no BUILD_ROOT ===\n'
btrfs subvolume list "$scratch/build"
printf '\n=== Insumos e resultados no BUILD_ROOT ===\n'
build=$scratch/build
for path in runs/fc47a513f623.RIUBwCTb candidates/fc47a513f623.RIUBwCTb \
    prata-installer-repack.tmRwhKrE secure-boot-seeds.Pspufi3c; do
    if [[ -d $build/$path ]]; then
        printf 'PRESENTE %s\n' "$path"
        if [[ -s $build/$path/SHA256SUMS && -s $build/$path/SHA256SUMS.sig ]]; then
            printf 'MANIFESTO_ASSINADO_PRESENTE %s\n' "$path"
        fi
        if [[ -s $build/$path/candidate/SHA256SUMS && -s $build/$path/candidate/SHA256SUMS.sig ]]; then
            printf 'MANIFESTO_ASSINADO_PRESENTE %s/candidate\n' "$path"
        fi
    else
        printf 'AUSENTE %s\n' "$path"
    fi
done
for name in secure-boot-plan secure-boot-qa prata-native-qa prata-live-diag prata-live-repack; do
    count=$(find "$build" -maxdepth 1 -type d -name "$name.*" -printf . | wc -c)
    printf '%s: %s diretórios\n' "$name" "$count"
done
if find "$build" "$toshiba" -maxdepth 2 -type d -name "prata-inputs-fc47a513f623.RIUBwCTb" -print -quit | grep -q .; then
    printf 'INSUMOS_ARQUIVADOS=PRESENTES (assinatura pendente de verificação)\n'
fi
for path in /home/pabloap/Projects/PrataOS /var/tmp/prata-build/runs/7e17b46db77f.4xAiVe7Q \
    /root/prata-signing-backup.npEIymkC; do
    if [[ -d $path ]]; then printf 'PRESENTE %s\n' "$path"; else printf 'AUSENTE %s\n' "$path"; fi
done
if find "$toshiba" -maxdepth 1 -type d -name 'PrataOS-20261210-144614' -print -quit | grep -q .; then
    printf 'BACKUP_ANTERIOR=PRESENTE (integridade e cobertura ainda não verificadas)\n'
fi
printf '\n=== Tamanho lógico (bytes, sem projeção de compressão) ===\n'
# Limit metadata inventory. Missing totals are explicit rather than guesses.
if ! timeout 45s du -s --apparent-size -B1 -- "$build" /home /var/tmp/prata-build; then
    printf 'TAMANHO_LOGICO=INCOMPLETO; repetir a medição direcionada antes de aprovar a cópia.\n'
fi
SCRIPT
