#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
mkdir -m700 "$dir/keys"
gpg --batch --homedir "$dir/keys" --passphrase '' --quick-gen-key 'PrataOS Test Signing' ed25519 sign 0
gpg --batch --homedir "$dir/keys" --export > "$dir/test.gpg"
(
    cd "$dir"
    printf test > target.squashfs
    sha256sum target.squashfs > SHA256SUMS
    gpg --batch --homedir "$dir/keys" --detach-sign SHA256SUMS
)
bash installer/verify-payload.sh "$dir" "$dir/test.gpg"
printf changed >> "$dir/target.squashfs"
if bash installer/verify-payload.sh "$dir" "$dir/test.gpg" 2>/dev/null; then
    echo 'O verificador aceitou mídia adulterada' >&2
    exit 1
fi

# A small opaque fixture verifies admission before the Portage resolver runs.
# No package install or compilation is needed.
seed=$dir/live-seed
test_run=$dir/run
mkdir -p "$seed/binpkgs/fixtures" "$test_run/inputs" "$test_run/output" "$test_run/roots/live/etc/portage"
cp "$dir/test.gpg" "$test_run/inputs/release.gpg"
gpg --batch --homedir "$dir/keys" --with-colons --list-keys |
    awk -F: '$1=="fpr" && !seen++ {print $10} END{exit !seen}' > "$test_run/inputs/release-key"
printf 'signed\n' > "$test_run/inputs/secure-boot"
snapshot=$(sed -n 's/^snapshot_commit=//p' manifests/gentoo-repository.lock)
printf 'COMMON_FLAGS="-O2 -pipe"\n' > "$test_run/roots/live/etc/portage/make.conf"
printf 'snapshot=%s\ntree=live\nCOMMON_FLAGS="-O2 -pipe"\n' "$snapshot" > "$seed/build.txt"
printf 'Opaque binpkg without a Portage operation.\n' > "$seed/binpkgs/fixtures/fixture-1.gpkg.tar"
(
    cd "$seed"
    sha256sum ./build.txt ./binpkgs/fixtures/fixture-1.gpkg.tar > SHA256SUMS
    gpg --batch --homedir "$dir/keys" --detach-sign SHA256SUMS
)
run="$test_run" project="$PWD" bash build/reuse-secure-binpkgs.sh live "$seed"
cmp "$seed/binpkgs/fixtures/fixture-1.gpkg.tar" \
    "$test_run/roots/live/var/cache/binpkgs/fixtures/fixture-1.gpkg.tar"
if run="$test_run" project="$PWD" bash build/reuse-secure-binpkgs.sh recovery "$seed" 2>/dev/null; then
    echo 'O reuso aceitou um pacote de outra árvore.' >&2
    exit 1
fi
# A fresh destination ensures rejection depends on the hash, not a collision.
mkdir -p "$dir/retry/roots/live/etc/portage" "$dir/retry/output"
cp -a "$test_run/inputs" "$dir/retry/inputs"
cp "$test_run/roots/live/etc/portage/make.conf" "$dir/retry/roots/live/etc/portage/"
printf 'tampered\n' >> "$seed/binpkgs/fixtures/fixture-1.gpkg.tar"
if run="$dir/retry" project="$PWD" bash build/reuse-secure-binpkgs.sh live "$seed" 2>/dev/null; then
    echo 'O reuso aceitou um GPKG alterado.' >&2
    exit 1
fi
