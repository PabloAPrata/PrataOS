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
