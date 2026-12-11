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
