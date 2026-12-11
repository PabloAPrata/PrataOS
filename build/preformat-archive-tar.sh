#!/usr/bin/env bash
# Use the same canonical stream to write and independently compare the backup.
prata_backup_tar() (
    unset TAR_OPTIONS
    export LC_ALL=C
    local source=${1:?Informe a raiz do grupo}
    local -a exclusions=()
    if [[ ${2:-} == system-root ]]; then
        exclusions=(--exclude=./var/tmp/prata-swap/swapfile)
    fi
    tar "${exclusions[@]}" --create --file=- --format=pax --numeric-owner --sort=name --one-file-system \
        --acls --xattrs --xattrs-include='*' --sparse --sparse-version=0.0 \
        --pax-option='exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime' \
        --directory="$source" .
)
