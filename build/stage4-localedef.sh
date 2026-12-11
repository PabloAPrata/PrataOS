#!/usr/bin/env bash
# Run inside the offline chroot with the locale tools from that root.
set -euo pipefail

locale_dir=/usr/lib/locale
archive=$locale_dir/locale-archive
locales=(C.UTF-8 pt_BR.UTF-8)
# The rootfs recipe also selects en_US. Keep it available when requested.
if [[ -f /etc/locale.gen ]]; then
    if grep -Eq '^[[:space:]]*en_US\.UTF-8[[:space:]]+UTF-8([[:space:]]|$)' /etc/locale.gen; then
        locales+=(en_US.UTF-8)
    else
        status=$?
        [[ $status == 1 ]] || exit "$status"
    fi
fi

check_archive_entries() {
    local listing=$1 name
    for name in "${locales[@]}"; do
        grep -Fx -- "${name%.UTF-8}.utf8" <<< "$listing" || return
    done
}

check_installed() {
    local listing name result
    listing=$(localedef --list-archive) || return
    check_archive_entries "$listing" || return
    for name in "${locales[@]}"; do
        result=$(env -u LOCPATH LC_ALL="$name" locale charmap 2>&1) || return
        [[ $result == UTF-8 ]] || { printf '%s: %s\n' "$name" "$result" >&2; return 1; }
        result=$(env -u LOCPATH LC_ALL="$name" locale -k collate-codeset 2>&1) || return
        [[ $result == 'collate-codeset="UTF-8"' ]] || { printf '%s: %s\n' "$name" "$result" >&2; return 1; }
    done
    result=$(env -u LOCPATH LC_ALL=pt_BR.UTF-8 locale -k decimal_point 2>&1) || return
    [[ $result == 'decimal_point=","' ]]
}

if [[ ${1:-} == --verify ]]; then
    check_installed
    exit
fi
[[ $# == 0 ]]

install -d -m755 -- "$locale_dir"
[[ ! -L $archive && ( ! -e $archive || -s $archive && -f $archive ) ]]
scratch=$(mktemp -d "$locale_dir/.prata-localedef.XXXXXXXX")
candidate=$scratch/usr/lib/locale/locale-archive
published=0
cleanup() {
    local status=$?
    if (( published && status != 0 )); then
        if [[ -f $scratch/original ]]; then
            mv -fT -- "$scratch/original" "$archive" || return 1
        else
            rm -f -- "$archive" || return 1
        fi
    fi
    rm -r -- "$scratch" || return 1
    return "$status"
}
trap cleanup EXIT

mkdir -p -- "${candidate%/*}"
if [[ -e $archive ]]; then
    localedef --list-archive | sort -u > "$scratch/before"
    cp -a --reflink=auto -- "$archive" "$scratch/original"
    cp -a --reflink=auto -- "$scratch/original" "$candidate"
else
    : > "$scratch/before"
fi

for name in "${locales[@]}"; do
    localedef --prefix="$scratch" --replace -i "${name%.UTF-8}" -f UTF-8 -- "$name"
done
localedef --prefix="$scratch" --list-archive | sort -u > "$scratch/after"
check_archive_entries "$(< "$scratch/after")"
comm -23 "$scratch/before" "$scratch/after" > "$scratch/missing"
if [[ -s $scratch/missing ]]; then
    cat "$scratch/missing" >&2
    exit 1
fi

chmod 0644 -- "$candidate"
mv -fT -- "$candidate" "$archive"
published=1
check_installed
sha256sum -- "$archive"
