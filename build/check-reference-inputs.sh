#!/usr/bin/env bash
# Compare input identities against an authenticated previous candidate.
set -euo pipefail
inputs=${run:?}/inputs
reference=$(realpath -e -- "${1:?Informe a release candidata de referência}")
cd "$reference"
gpgv --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
awk '$2=="./inputs.sha256" {print; ++n} END{exit n!=1}' SHA256SUMS | sha256sum --strict -c -
for name in stage3 repository.sha256 k0.tar.zst k1.tar.zst k2.tar.zst cpu-flags nvidia-policy k3-experiment secure-boot; do
    awk -v name="$name" '$2==name {print; ++n} END{exit n!=1}' inputs.sha256 |
        (cd "$inputs"; sha256sum --strict -c -)
done
if [[ $(cat "$inputs/secure-boot") == signed ]]; then
    for name in sb-refind.efi sb-stub.efi sb-efi.pem sb-module.pem; do
        awk -v name="$name" '$2==name {print; ++n} END{exit n!=1}' inputs.sha256 |
            (cd "$inputs"; sha256sum --strict -c -)
    done
fi
sha256sum SHA256SUMS > "$run/output/reference-candidate.txt"
for tree in target replay live recovery; do
    name=$tree-packages.tsv
    awk -v name="./$name" '$2==name {print; ++n} END{exit n!=1}' SHA256SUMS |
        sha256sum --strict -c -
    install -m600 "$name" "$inputs/reference-$name"
done
awk '$2=="./target.squashfs" {print; ++n} END{exit n!=1}' SHA256SUMS |
    sha256sum --strict -c -
unsquashfs -cat target.squashfs var/lib/portage/world > "$inputs/reference-world"
[[ -s $inputs/reference-world ]]
