#!/usr/bin/env bash
set -euo pipefail
umask 077

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
packager=$project/build/core-release-trust.sh
work=$(mktemp -d)
cleanup() {
    gpgconf --homedir "$work/gnupg" --kill gpg-agent || true
    rm -rf -- "$work"
}
trap cleanup EXIT
mkdir -p "$work/gnupg" "$work/payload"
gpg=(gpg --no-options --batch --homedir "$work/gnupg" --pinentry-mode loopback --passphrase '')
payload=$work/payload
stage=gentoo-prata-core-stage4.tar.zst
nvidia=nvidia-k2-595.112.07.tar
printf 'Stage 4 de teste\n' | zstd -q -o "$payload/$stage"
touch "$payload/k0.tar.zst" "$payload/k1.tar.zst" "$payload/$nvidia"
(cd "$payload"; sha256sum "$stage" k0.tar.zst k1.tar.zst "$nvidia" > SHA256SUMS)

bash "$packager" reference "$payload" > "$work/core.ref"
digest=$(sha256sum "$payload/SHA256SUMS")
printf 'PRATA_CORE_MANIFEST_V1\t%s\n' "${digest%% *}" | cmp - "$work/core.ref"
"${gpg[@]}" --quick-generate-key 'Prata Core QA' ed25519 sign 0
"${gpg[@]}" --quick-generate-key 'Prata Outra Chave QA' ed25519 sign 0
fingerprint=$("${gpg[@]}" --with-colons --list-keys 'Prata Core QA' |
    awk -F: '$1=="fpr" && !printed { print $10; printed=1 }')
"${gpg[@]}" --export "$fingerprint" > "$work/public.gpg"
"${gpg[@]}" --export > "$work/multiple.gpg"
"${gpg[@]}" --export-secret-keys "$fingerprint" > "$work/secret.gpg"
"${gpg[@]}" --local-user "$fingerprint" --detach-sign --output "$work/core.sig" "$work/core.ref"
ref=$work/core.ref
sig=$work/core.sig
key=$work/public.gpg

package() {
    bash "$packager" package "$payload" "$1" "$2" "$3" "$4" "$5"
}
reject() {
    local destination=$5
    if package "$@" > "$work/rejected" 2>&1; then
        echo 'O pacote indevido foi aceito.' >&2
        exit 1
    fi
    [[ ! -e $destination ]]
}

package "$ref" "$sig" "$key" "$fingerprint" "$work/trust"
gpgv --keyring "$work/trust/releases.gpg" "$work/trust/core-manifest.ref.sig" "$work/trust/core-manifest.ref"
[[ $(find "$work/trust" -maxdepth 1 -type f | wc -l) == 3 ]]
cmp "$key" "$work/trust/releases.gpg"
wrong=$(printf '%040d' 0)
reject "$ref" "$sig" "$key" "$wrong" "$work/wrong-fingerprint"
reject "$ref" "$sig" "$work/multiple.gpg" "$fingerprint" "$work/multiple"
reject "$ref" "$sig" "$work/secret.gpg" "$fingerprint" "$work/secret"
printf 'assinatura inválida\n' > "$work/bad.sig"
reject "$ref" "$work/bad.sig" "$key" "$fingerprint" "$work/bad-signature"
printf 'PRATA_CORE_MANIFEST_V1\t%064d\n' 0 > "$work/other.ref"
reject "$work/other.ref" "$sig" "$key" "$fingerprint" "$work/other-reference"
if package "$ref" "$sig" "$key" "$fingerprint" "$work/trust" > "$work/rejected" 2>&1; then exit 1; fi
cmp "$sig" "$work/trust/core-manifest.ref.sig"

printf 'alteração\n' >> "$payload/k0.tar.zst"
if bash "$packager" reference "$payload" > "$work/rejected" 2>&1; then exit 1; fi
printf 'Pacote válido, adulterações e rejeição de chaves indevidas verificados.\n'

# Full uses a distinct signed reference; do not rename the payload as Core.
source "$project/installer/core-payload.sh"
full=$work/full-payload
mkdir "$full"
cp "$payload/"{k1.tar.zst,"$nvidia"} "$full/"
touch "$full/k0.tar.zst"
cp "$payload/$stage" "$full/$PRATA_FULL_STAGE4"
(cd "$full"; sha256sum "$PRATA_FULL_STAGE4" k0.tar.zst k1.tar.zst "$nvidia" > SHA256SUMS)
full_manifest=$(prata_core_manifest "$full" release)
[[ $(prata_payload_edition "$full_manifest") == full ]]
full_digest=$(prata_core_manifest_digest "$full_manifest")
bash "$packager" reference "$full" > "$work/full.ref"
printf 'PRATA_FULL_MANIFEST_V1\t%s\n' "$full_digest" | cmp - "$work/full.ref"
"${gpg[@]}" --local-user "$fingerprint" --detach-sign --output "$work/full.sig" "$work/full.ref"
bash "$packager" package "$full" "$work/full.ref" "$work/full.sig" "$key" "$fingerprint" "$work/full-trust"
[[ ! -e $work/full-trust/core-manifest.ref ]]
gpgv --keyring "$work/full-trust/releases.gpg" "$work/full-trust/full-manifest.ref.sig" "$work/full-trust/full-manifest.ref"
if bash "$packager" package "$full" "$ref" "$sig" "$key" "$fingerprint" "$work/rejected-core-for-full"; then exit 1; fi
# A valid signature over a Core prefix with the Full digest must still fail.
printf 'PRATA_CORE_MANIFEST_V1\t%s\n' "$full_digest" > "$work/wrong-edition.ref"
"${gpg[@]}" --local-user "$fingerprint" --detach-sign --output "$work/wrong-edition.sig" "$work/wrong-edition.ref"
if bash "$packager" package "$full" "$work/wrong-edition.ref" "$work/wrong-edition.sig" "$key" "$fingerprint" "$work/rejected-edition"; then exit 1; fi
[[ ! -e $work/rejected-edition ]]
cp "$full/SHA256SUMS" "$work/full-clean"
cp "$payload/$stage" "$full/$stage"
(cd "$full"; sha256sum "$stage" >> SHA256SUMS)
if prata_core_manifest "$full" release; then exit 1; fi
cp "$work/full-clean" "$full/SHA256SUMS"
rm "$full/$stage"
printf 'adulterado\n' >> "$full/k1.tar.zst"
if bash "$packager" reference "$full" > "$work/rejected" 2>&1; then exit 1; fi
if prata_payload_capacity full 26843545599; then exit 1; fi
prata_payload_capacity full 26843545600
prata_payload_capacity core 8589934592
if prata_payload_capacity core 8589934591; then exit 1; fi
printf 'FULL_TRUST_TESTS_OK\n'
