#!/usr/bin/env bash
# objcopy also rewrites PE headers with --dump-section. Use a disposable
# regular file for that output; omitting it would rewrite the input UKI.
prata_dump_uki_sections() (
    local uki=${1:?} scratch=${2:?} temporary spec name path
    local -a options=()
    shift 2
    [[ $# -gt 0 ]] || return 2
    for spec in "$@"; do
        name=${spec%%=*}
        path=${spec#*=}
        [[ $name =~ ^\.[[:alnum:]]+$ && $path != "$spec" && -n $path &&
            ! -e $path && ! -L $path ]] || return 2
        options+=(--dump-section "$spec")
    done
    temporary=$(mktemp "$scratch/.pe-copy.XXXXXXXX") || return
    trap 'rm -f -- "$temporary"' EXIT
    objcopy "${options[@]}" -- "$uki" "$temporary" || return
    for spec in "$@"; do
        if [[ ! -s ${spec#*=} ]]; then
            printf 'Seção PE ausente ou vazia: %s\n' "${spec%%=*}" >&2
            return 1
        fi
    done
)
