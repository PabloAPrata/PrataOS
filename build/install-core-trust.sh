#!/usr/bin/env bash
set -euo pipefail
umask 022

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source_dir="$project/installer/trust/core"

[[ $# == 1 ]] || {
    echo "Uso: $0 DIRETORIO_ROOTFS" >&2
    exit 2
}

root=$(realpath -e -- "$1")
[[ -d "$root" && "$root" != / ]]

echo "===== VALIDAR CONFIANCA OFICIAL ====="

(
    cd "$source_dir"
    sha256sum --strict -c - <<'SUMS'
80fef434d1d3133ab4e987ec445be47a667f9b9450cb355b5659121892ba30ca  core-manifest.ref
dff7cba18cab01c016a28dee20ce90fee9b5737ea427e0b4ab3e788d3cc8231a  core-manifest.ref.sig
f69579e3a85b023c3aced9506a6380235645ae0a8f90f93cab6b0fd8c40e88ab  releases.gpg
SUMS
)

dest="$root/usr/share/prata-installer/trust"

for path in usr usr/share usr/share/prata-installer \
    usr/share/prata-installer/trust; do
    [[ ! -L "$root/$path" ]]
done

[[ ! -e "$dest" ]]

install -d -m755 "$dest"

install -m644 \
    "$source_dir/core-manifest.ref" \
    "$source_dir/core-manifest.ref.sig" \
    "$source_dir/releases.gpg" \
    "$dest/"

echo "Confianca oficial instalada em $dest"
