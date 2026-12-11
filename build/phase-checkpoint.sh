#!/usr/bin/env bash
# Called with BUILD_ROOT locked. Keep baseline and partial state in the RUN.

prata_checkpoint_save() {
    local name=$1 path draft
    shift
    mkdir -p "$run/checkpoints"
    [[ ! -e $run/checkpoints/$name ]] || return 0
    draft=$(mktemp -d "$run/checkpoints/.draft.XXXXXXXX")
    printf '%s\n' "$@" > "$draft/paths"
    for path; do
        [[ $path =~ ^[[:alnum:]_/-]+$ && $path != /* && $path != *..* ]] || return 1
        if [[ -e $run/$path || -L $run/$path ]]; then
            mkdir -p -- "$draft/tree/$(dirname -- "$path")"
            cp -a --reflink=always -- "$run/$path" "$draft/tree/$path"
        fi
    done
    mv -T -- "$draft" "$run/checkpoints/$name"
}

prata_checkpoint_restore() {
    local name=$1 path evidence baseline
    baseline=$run/checkpoints/$name
    [[ -s $baseline/paths ]] || return 1
    evidence=$(mktemp -d "$run/logs/$name-rollback.XXXXXXXX")
    printf 'Estado interrompido preservado em %s\n' "$evidence"
    while IFS= read -r path; do
        [[ $path =~ ^[[:alnum:]_/-]+$ && $path != /* && $path != *..* ]] || return 1
        if [[ -e $baseline/tree/$path || -L $baseline/tree/$path ]]; then
            mkdir -p -- "$evidence/restore/$(dirname -- "$path")"
            cp -a --reflink=always -- "$baseline/tree/$path" "$evidence/restore/$path"
        fi
    done < "$baseline/paths"
    while IFS= read -r path; do
        if [[ -e $run/$path || -L $run/$path ]]; then
            mkdir -p -- "$evidence/partial/$(dirname -- "$path")"
            mv -T -- "$run/$path" "$evidence/partial/$path"
        fi
        if [[ -e $evidence/restore/$path || -L $evidence/restore/$path ]]; then
            mkdir -p -- "$run/$(dirname -- "$path")"
            mv -T -- "$evidence/restore/$path" "$run/$path"
        fi
    done < "$baseline/paths"
}

prata_checkpoint_merge() {
    local name=$1 tree=$2
    shift 2
    [[ ! -f $run/checkpoints/$name/complete ]] || return 0
    if [[ -f $run/checkpoints/$name/started ]]; then
        prata_checkpoint_restore "$name"
    else
        prata_checkpoint_save "$name" "roots/$tree"
        touch "$run/checkpoints/$name/started"
    fi
    "$@"
    touch "$run/checkpoints/$name/complete"
}
