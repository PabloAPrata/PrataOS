#!/bin/bash
set -euo pipefail

prata_error() {
    printf 'PrataOS Live: %s\n' "$*" >&2
    exit 1
}

# Read identity and hash from the effective kernel command line. Dracut's
# shell libraries initialize tracing and are not compatible with strict mode.
prata_read_live_parameters() {
    local -a args
    local token label='' hash=''
    read -r -a args || return 1
    for token in "${args[@]}"; do
        case "$token" in
            root=*)
                [[ -z $label ]] || return 1
                case "$token" in
                    root=live:CDLABEL=PRATA_LIVE|root=live:CDLABEL=PRATA_RECOVERY) label=${token##*=} ;;
                    *) return 1 ;;
                esac
                ;;
            prata.verity=*)
                [[ -z $hash && ${token#*=} =~ ^[a-f0-9]{64}$ ]] || return 1
                hash=${token#*=}
                ;;
        esac
    done
    [[ -n $label && -n $hash ]] || return 1
    printf '%s %s\n' "$label" "$hash"
}

prata_check_media() {
    local device=$1 label=$2 type found_label
    # Probe the block device itself, including an ISO mapped by Ventoy.
    type=$(blkid -p -s TYPE -o value -- "$device") || prata_error "não foi possível identificar $device."
    found_label=$(blkid -p -s LABEL -o value -- "$device") || prata_error "volume sem label: $device"
    [[ $type == iso9660 && $found_label == "$label" ]] ||
        prata_error "esperado ISO9660 $label em $device; encontrado $type $found_label."
}

prata_main() {
    local params label hash device source_dir data tree
    device=${1:-}
    params=$(prata_read_live_parameters < /proc/cmdline) ||
        prata_error 'label da mídia ou hash dm-verity inválido na linha de comando.'
    read -r label hash <<< "$params"
    [[ -b $device ]] || prata_error "dispositivo de mídia indisponível: $device"
    prata_check_media "$device" "$label"

    source_dir=/run/initramfs/prata-source
    mkdir -p "$source_dir"
    mount -t iso9660 -o ro,nodev,nosuid,noexec "$device" "$source_dir" ||
        prata_error "falha ao montar $device como ISO9660."
    [[ -d $source_dir/LiveOS && ! -L $source_dir/LiveOS &&
        -f $source_dir/LiveOS/squashfs.img && ! -L $source_dir/LiveOS/squashfs.img &&
        -f $source_dir/LiveOS/squashfs.verity && ! -L $source_dir/LiveOS/squashfs.verity ]] ||
        prata_error 'SquashFS ou árvore dm-verity ausente em LiveOS.'
    data=$(losetup --find --show --read-only "$source_dir/LiveOS/squashfs.img") ||
        prata_error 'falha ao abrir o SquashFS em loop.'
    tree=$(losetup --find --show --read-only "$source_dir/LiveOS/squashfs.verity") ||
        prata_error 'falha ao abrir a árvore dm-verity em loop.'
    veritysetup open "$data" prata-verified "$tree" "$hash" ||
        prata_error 'falha ao abrir o mapper dm-verity.'
    [[ -b /dev/mapper/prata-verified ]] || prata_error 'mapper dm-verity indisponível.'
    exec /sbin/prata-dmsquash-original /dev/mapper/prata-verified
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    prata_main "$@"
fi
