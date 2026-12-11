#!/usr/bin/env bash
# Source inspection shared by the inventory and backup.
prata_require_readonly_source() {
    local fstype=$1 options=",$2,"
    if [[ $options != *,ro,* || $options == *,rw,* ]]; then
        printf 'A origem precisa estar montada somente leitura.\n' >&2
        return 1
    fi
    if [[ $fstype == btrfs && $options != *,rescue=nologreplay,* &&
        $options != *,nologreplay,* && $options != *,norecovery,* ]]; then
        printf 'Monte a origem Btrfs com ro,rescue=nologreplay antes de continuar.\n' >&2
        return 1
    fi
}

prata_mount_btrfs_inventory() {
    local source=$1 target=$2 options
    if ! mount -t btrfs -o ro,rescue=nologreplay,nosuid,nodev,noexec,subvolid=5 -- "$source" "$target"; then
        printf 'Falha ao montar o BUILD_ROOT com ro,rescue=nologreplay.\n' >&2
        return 1
    fi
    options=$(findmnt -M "$target" -nro OPTIONS) || return
    prata_require_readonly_source btrfs "$options"
}

prata_probe_jogos() {
    local info status reason
    if ! command -v ntfsinfo >/dev/null; then
        printf 'JOGOS_INSPECAO=INDISPONIVEL motivo=NTFSINFO_AUSENTE\n'
    elif info=$(ntfsinfo -m "$1" 2>&1); then
        if awk -F: '
            {
                sub(/^[[:space:]]+/, "", $1)
                if ($2 !~ /^[[:space:]]*[0-9]+([[:space:]]|$)/) next
            }
            $1=="Cluster Size" {size=$2+0; sizes++}
            $1=="Volume Size in Clusters" {total=$2+0; totals++}
            $1=="Free Clusters" {free=$2+0; counts++}
            END {
                if (sizes!=1 || totals!=1 || counts!=1 || !size || !total || free>total) exit 1
                printf "JOGOS_BYTES_ALOCADOS=%.0f\nJOGOS_BYTES_TOTAL=%.0f\n", (total-free)*size, total*size
            }' <<< "$info"; then
            printf 'JOGOS_INSPECAO=OK\n'
            return 0
        fi
        printf 'JOGOS_INSPECAO=INCONCLUSIVA motivo=METADADOS_INCOMPLETOS\n'
    else
        status=$?
        reason=FALHA_NTFSINFO
        case "${info,,}" in
            *scheduled\ for\ check*|*marked\ for\ check*|*scheduled\ for\ a\ check*)
                reason=VERIFICACAO_PENDENTE_WINDOWS ;;
        esac
        printf 'JOGOS_INSPECAO=RECUSADA motivo=%s codigo=%s\n' "$reason" "$status"
    fi
    printf 'JOGOS_BYTES_ALOCADOS=INDETERMINADO\n'
}
