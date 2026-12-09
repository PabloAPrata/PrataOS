#!/usr/bin/env bash
set -euo pipefail
payload=${1:?Informe o diretório do payload}
keyring=${2:-/usr/share/prata/release.gpg}
cd -- "$payload"
gpgv --keyring "$keyring" SHA256SUMS.sig SHA256SUMS
[[ $(wc -l < SHA256SUMS) == 1 ]]
grep -Exq '[0-9a-f]{64}  target\.squashfs' SHA256SUMS
sha256sum --strict -c SHA256SUMS
