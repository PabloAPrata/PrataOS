#!/usr/bin/env bash
set -euo pipefail
source build/preformat-source.sh

mount_calls=0
mount() {
    [[ $# == 7 && $1 == -t && $2 == btrfs && $3 == -o &&
        $4 == ro,rescue=nologreplay,nosuid,nodev,noexec,subvolid=5 &&
        $5 == -- && $6 == /dev/fixture && $7 == /tmp/fixture ]] || return 99
    mount_calls=$((mount_calls + 1))
    return "${mount_status:-0}"
}
findmnt() {
    [[ $# == 4 && $1 == -M && $2 == /tmp/fixture && $3 == -nro && $4 == OPTIONS ]] ||
        return 99
    printf '%s\n' "$mount_options"
}
mount_options=ro,nosuid,rescue=nologreplay
prata_mount_btrfs_inventory /dev/fixture /tmp/fixture
[[ $mount_calls == 1 ]]
if mount_status=32 prata_mount_btrfs_inventory /dev/fixture /tmp/fixture 2>/dev/null; then exit 1; fi
[[ $mount_calls == 2 ]]
if mount_options=ro,nosuid prata_mount_btrfs_inventory /dev/fixture /tmp/fixture 2>/dev/null; then exit 1; fi
[[ $mount_calls == 3 ]]
if prata_require_readonly_source btrfs rw,rescue=nologreplay 2>/dev/null; then exit 1; fi
if prata_require_readonly_source btrfs ro,space_cache=v2 2>/dev/null; then exit 1; fi
prata_require_readonly_source btrfs ro,norecovery
prata_require_readonly_source vfat ro,nodev
printf 'AUDITORIA_BTRFS_SOMENTE_LEITURA=OK\n'

ntfsinfo() {
    [[ $# == 2 && $1 == -m && $2 == /dev/jogos-fixture ]] || return 99
    case "$ntfs_case" in
        scheduled)
            printf 'Volume is scheduled for check. Boot into Windows, or use the force option.\n' >&2
            return 1
            ;;
        error) printf 'Permission denied\n' >&2; return 13 ;;
        incomplete) printf '\tCluster Size: 4096\n' ;;
        complete)
            printf '\tCluster Size: 4096\n\tVolume Size in Clusters: 100\n\tFree Clusters: 25 (25.00%%)\n'
            ;;
    esac
}
report=$(ntfs_case=scheduled prata_probe_jogos /dev/jogos-fixture)
[[ $report == $'JOGOS_INSPECAO=RECUSADA motivo=VERIFICACAO_PENDENTE_WINDOWS codigo=1\nJOGOS_BYTES_ALOCADOS=INDETERMINADO' ]]
report=$(ntfs_case=error prata_probe_jogos /dev/jogos-fixture)
[[ $report == $'JOGOS_INSPECAO=RECUSADA motivo=FALHA_NTFSINFO codigo=13\nJOGOS_BYTES_ALOCADOS=INDETERMINADO' ]]
report=$(ntfs_case=incomplete prata_probe_jogos /dev/jogos-fixture)
[[ $report == $'JOGOS_INSPECAO=INCONCLUSIVA motivo=METADADOS_INCOMPLETOS\nJOGOS_BYTES_ALOCADOS=INDETERMINADO' ]]
report=$(ntfs_case=complete prata_probe_jogos /dev/jogos-fixture)
[[ $report == $'JOGOS_BYTES_ALOCADOS=307200\nJOGOS_BYTES_TOTAL=409600\nJOGOS_INSPECAO=OK' ]]
[[ $mount_calls == 3 ]]
printf 'AUDITORIA_NTFS_SEM_FORCAR=OK\n'
