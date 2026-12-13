#!/usr/bin/env bash
set -euo pipefail
out=${run:?}/output
(
    cd "$out"
    gpgv --keyring "$run/inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
    sha256sum --strict -c SHA256SUMS
)
bash "$(dirname -- "$0")/check-personal-media-layout.sh"
