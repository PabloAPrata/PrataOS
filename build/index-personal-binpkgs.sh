#!/usr/bin/env bash
# Rebuild a local Packages index after authenticated GPKGs have been copied.
set -euo pipefail
tree=${1:?Informe a árvore}
case "$tree" in target|live|recovery) ;; *) exit 2 ;; esac
root=${run:?}/roots/$tree
report=$run/logs/index-$tree.log
expected=$(wc -l < "$run/output/reused-$tree-binpkgs.txt")
[[ $expected -gt 0 ]]
if ! bash build/personal-chroot.sh offline "$root" bash -euo pipefail -c '
    if [[ -n $2 ]]; then
        export BINPKG_GPG_VERIFY_GPG_HOME="$2"
        export FEATURES="$FEATURES -binpkg-ignore-signature binpkg-request-signature"
    fi
    pkgdir=$(portageq envvar PKGDIR)
    printf "PKGDIR=%s\n" "$pkgdir"
    printf "BINPKG_FORMAT=%s\n" "$(portageq envvar BINPKG_FORMAT)"
    printf "FEATURES=%s\n" "$(portageq envvar FEATURES)"
    printf "EMERGE_DEFAULT_OPTS=%s\n" "$(portageq envvar EMERGE_DEFAULT_OPTS)"
    [[ $pkgdir == /var/cache/binpkgs && -d $pkgdir && ! -L $pkgdir ]]
    count=$(find "$pkgdir" -type f -name "*.gpkg.tar" -printf "." | wc -c)
    printf "GPKGs visíveis no chroot=%s; importados=%s\n" "$count" "$1"
    [[ $count == "$1" ]]
    emaint --fix binhost
    [[ -s $pkgdir/Packages ]]
    indexed=$(awk "\$1 == \"PACKAGES:\" {print \$2; exit}" "$pkgdir/Packages")
    printf "GPKGs no índice Packages=%s\n" "$indexed"
    [[ $indexed == "$1" ]]
' bash "$expected" "${2:-}" > "$report" 2>&1; then
    cat "$report" >&2
    printf 'Falha no índice autenticado de %s. Confira localização, layout e mensagens de assinatura.\n' "$tree" >&2
    exit 1
fi
awk '/^(PKGDIR|GPKGs)/ {print}' "$report"
