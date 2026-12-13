#!/usr/bin/env bash
# Helpers for reusing source ISO extractions, after authenticating the ISO.

prata_check_squashfs_zstd() (
    local work
    work=$(mktemp -d) || return 1
    trap 'rm -rf -- "$work"' EXIT
    mkdir "$work/input" || return 1
    printf '%s\n' 'PrataOS SquashFS check' > "$work/input/probe" || return 1
    mksquashfs "$work/input" "$work/probe.sqfs" -noappend -comp zstd -processors 1 >/dev/null || return 1
    unsquashfs -processors 1 -cat "$work/probe.sqfs" probe | cmp "$work/input/probe" -
)

prata_install_recovered_unsquashfs() {
    local binary=$1 live=$2
    # Ubuntu Noble amd64 squashfs-tools 1:4.6.1-1build1 from its signed archive.
    local sha256=b305985eb764b6d0ef757571e3e44044ebf71c827c4263efe576e9e14b4abcfb
    [[ -f $binary ]] || return 1
    printf '%s  %s\n' "$sha256" "$binary" | sha256sum --strict -c - || return 1
    install -Dm755 -- "$binary" "$live/usr/libexec/prata-installer-tools/unsquashfs"
}

prata_read_uki_live_parameters() {
    local raw=''
    [[ -s $1 ]] || return 1
    # objcopy can include a terminating NUL or PE padding. Reject text after
    # the first NUL and pass one newline to the parser shared with Dracut.
    IFS= read -r -d '' raw < "$1" || [[ -n $raw ]] || return 1
    raw=${raw%$'\n'}
    [[ $raw != *$'\n'* && $raw != *$'\r'* ]] || return 1
    [[ $raw == "$(tr -d '\000' < "$1")" ]] || return 1
    prata_read_live_parameters <<< "$raw"
}

prata_compare_iso_member() {
    local iso=$1 member=$2 file=$3
    local layout extent start blocks bytes offset=0 next=0
    local iso_size file_size
    iso_size=$(stat -c %s -- "$iso") || return
    file_size=$(stat -c %s -- "$file") || return
    # report_sections gives the byte count for each extent, including members
    # split across multiple extents by ISO level 3.
    layout=$(LC_ALL=C xorriso -indev "$iso" -find "$member" -exec report_sections -- |
        awk -F, '/^File data lba:/ {sub(/^File data lba:/, "", $1); print $1, $2, $3, $4; ++n}
            END {exit !n}') || return
    while read -r extent start blocks bytes; do
        [[ $extent =~ ^[0-9]+$ && $start =~ ^[0-9]+$ &&
            $blocks =~ ^[0-9]+$ && $bytes =~ ^[0-9]+$ ]] || return 1
        ((extent == next && start >= 16 && bytes > 0 && blocks == (bytes + 2047) / 2048 &&
            (start + blocks) * 2048 <= iso_size && offset + bytes <= file_size)) || return 1
        cmp -s -i "$((start * 2048)):$offset" -n "$bytes" -- "$iso" "$file" || return
        offset=$((offset + bytes))
        next=$((next + 1))
    done <<< "$layout"
    ((offset == file_size))
}

prata_reuse_iso_extraction() {
    local iso=$1 previous=$2 stage=$3 source member
    for source in esp squashfs verity; do
        [[ -f $previous/$source && ! -L $previous/$source && -s $previous/$source ]] || return 1
        case "$source" in
            esp) member=/boot/efi.img ;;
            squashfs) member=/LiveOS/squashfs.img ;;
            verity) member=/LiveOS/squashfs.verity ;;
        esac
        cp --reflink=auto -- "$previous/$source" "$stage/$source" || return
        prata_compare_iso_member "$iso" "$member" "$stage/$source" || {
            printf 'Extração anterior diverge da ISO autenticada: %s\n' "$member" >&2
            return 1
        }
    done
}

prata_compare_live_trees() {
    local expected=$1 actual=$2 report=$3 status=0
    # Ignore times: the SquashFS extraction and the ephemeral overlay perform
    # the same installer writes in different invocations.
    if ! rsync -aHAXn --numeric-ids --size-only --delete --no-times --itemize-changes \
        --out-format='%i %n%L' -- "$expected/" "$actual/" > "$report"; then
        printf 'Falha ao comparar a raiz Live. Consulte %s.\n' "$report" >&2
        return 1
    fi
    if [[ -s $report ]]; then
        status=42
    else
        python3 build/repack-compare-live-files.py "$expected" "$actual" >> "$report" 2>&1 || status=$?
    fi
    case "$status" in
        0) return 0 ;;
        42) printf 'Raiz Live anterior divergente. Consulte %s.\n' "$report" >&2; return 42 ;;
        *) printf 'Falha na comparação dos arquivos. Consulte %s.\n' "$report" >&2; return 1 ;;
    esac
}

prata_reuse_iso_esp() {
    local iso=$1 previous=$2 stage=$3
    [[ -f $previous/esp && ! -L $previous/esp && -s $previous/esp ]] || return 1
    cp --reflink=auto -- "$previous/esp" "$stage/esp" || return
    prata_compare_iso_member "$iso" /boot/efi.img "$stage/esp"
}
