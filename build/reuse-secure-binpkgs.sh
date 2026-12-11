#!/usr/bin/env bash
set -euo pipefail
source boot/secure-boot.sh
inputs=${run:?}/inputs
[[ $(cat "$inputs/secure-boot") == signed ]]
tree=${1:?Informe a árvore de destino}
case "$tree" in target|live|recovery) ;; *) exit 2 ;; esac
previous=$(realpath -e -- "${2:?Informe os binpkgs autenticados}")
[[ $previous != "$run/"* && -d $previous/binpkgs ]]
config=$run/roots/$tree/etc/portage/make.conf
destination=$run/roots/$tree/var/cache/binpkgs
{
    cd "$previous"
    key=$(cat "$inputs/release-key")
    gpgv --status-fd 1 --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
    awk '$2 == "./build.txt" {print; count++} END {exit count != 1}' SHA256SUMS |
        sha256sum --strict -c - >&2
    snapshot=$(sed -n 's/^snapshot_commit=//p' "$project/manifests/gentoo-repository.lock")
    grep -Fxq "snapshot=$snapshot" build.txt
    # Existing candidates document the target without a tree field.
    if [[ $tree != target ]] || grep -q '^tree=' build.txt; then
        [[ $(sed -n 's/^tree=//p' build.txt) == "$tree" ]] || die "Tipo de árvore incompatível."
    fi
    for setting in COMMON_FLAGS CFLAGS CXXFLAGS FCFLAGS FFLAGS RUSTFLAGS CPU_FLAGS_X86 VIDEO_CARDS; do
        actual=$(grep -E "^$setting=" "$config" || true)
        expected=$(grep -E "^$setting=" build.txt || true)
        [[ $actual == "$expected" ]] || die "Binpkgs de reuso têm configuração diferente: $setting"
    done
    # Copy only regular packages listed by the signed manifest. Regenerate the
    # Portage index locally rather than reusing repository paths from the old run.
    install -d "$destination"
    found=0
    while read -r digest file; do
        [[ $file =~ ^\./binpkgs/[[:alnum:]_.+/-]+\.gpkg\.tar$ ]] || continue
        [[ $digest =~ ^[[:xdigit:]]{64}$ && $file != */../* && $file != */./* &&
            $(realpath -e -- "$file") == "$previous/${file#./}" ]]
        package=$destination/${file#./binpkgs/}
        [[ ! -L $package ]]
        if [[ -e $package ]]; then
            [[ -f $package ]]
            printf '%s  %s\n' "$digest" "$package" | sha256sum --strict -c - >&2
        else
            install -d -- "${package%/*}"
            stage=$(mktemp "${package%/*}/.prata-binpkg.XXXXXXXX")
            if ! cp --reflink=auto -- "$file" "$stage" ||
                ! printf '%s  %s\n' "$digest" "$stage" | sha256sum --strict -c - >&2; then
                rm -f -- "$stage"
                die "Cópia inválida: $file"
            fi
            chmod 0644 "$stage"
            mv -T -- "$stage" "$package"
        fi
        printf '%s  %s\n' "$digest" "${file#./binpkgs/}"
        found=1
    done < SHA256SUMS
    [[ $found == 1 ]] || die "Nenhum GPKG autenticado no candidato anterior."
} > "$run/output/reused-$tree-binpkgs.txt"
cp -- "$previous/SHA256SUMS" "$run/output/reused-$tree-source.sha256"
cp -- "$previous/SHA256SUMS.sig" "$run/output/reused-$tree-source.sha256.sig"
cp -- "$previous/build.txt" "$run/output/reused-$tree-source-build.txt"
