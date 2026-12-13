#!/usr/bin/env bash
# Shared checks used by native QA against a private BUILD_ROOT.
set -euo pipefail
umask 077
export LC_ALL=C
[[ $EUID == 0 ]] || { echo 'Execute no terminal nativo como root.' >&2; exit 1; }
ops=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
destination=$(realpath -e -- "${BUILD_ROOT:?Informe BUILD_ROOT}")
fail() { printf '%s\n' "$*" >&2; exit 1; }
check_destination() {
    [[ $destination != / && $(stat -f -c %T "$destination") == btrfs &&
        $(stat -c '%u:%a' "$destination") == 0:700 ]] || fail 'BUILD_ROOT precisa ser Btrfs privado, root:0700.'
}
qa_sbverify() {
    if [[ -z $1 ]]; then
        command -v sbverify || fail 'Disponibilize sbverify autenticado ou informe TOOLS_ROOT.'
    else
        local tools
        tools=$(realpath -e -- "$1")
        [[ -d $tools && $(stat -c '%u:%a' "$tools") == 0:700 ]] || fail 'TOOLS_ROOT precisa ser root:0700.'
        (cd "$tools"; sha256sum --strict --quiet -c SHA256SUMS)
        [[ -x $tools/bin/sbverify ]] || fail 'sbverify ausente no bundle.'
        printf '%s\n' "$tools/bin/sbverify"
    fi
}

qa_candidate() {
    local candidate
    if [[ -z ${2:-} ]]; then
        printf '%s\n' "$destination/candidates/$1"
        return
    fi
    candidate=$(realpath -e -- "$2")
    [[ $candidate =~ ^"$destination"/prata-installer-repack\.[[:alnum:]]{8}/candidate$ &&
        $(stat -c '%u:%a' "$candidate/..") == 0:700 && -d $candidate ]] ||
        fail 'Candidata derivada fora da área privada de reempacotamento.'
    grep -Fqx "source_run=$1" "$candidate/proveniencia.txt"
    printf '%s\n' "$candidate"
}

qa_recovered_candidate() {
    [[ $1 == fc47a513f623.RIUBwCTb && $2 != "$destination/candidates/$1" &&
        -f $2/proveniencia.txt ]] && grep -Fxq 'source_type=authenticated-iso' "$2/proveniencia.txt"
}
