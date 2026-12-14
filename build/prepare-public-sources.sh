#!/usr/bin/env bash
# Prepare the fixed public inputs in a new directory, without building packages.
set -euo pipefail
umask 077
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$project"
[[ $# == 1 ]] || { echo 'Uso: prepare-public-sources.sh DIRETÓRIO_NOVO' >&2; exit 2; }
destination=$(realpath -m -- "$1")
[[ $destination != "$project" && $destination != "$project/"* && ! -e $destination ]] || {
    echo 'Use um diretório novo fora do checkout.' >&2
    exit 1
}
for tool in curl dpkg-deb git gpg gpgv python3; do command -v "$tool" >/dev/null; done
commit=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\)$/\1/p' manifests/gentoo-repository.lock)
source_url=$(sed -n 's/^source=//p' manifests/gentoo-repository.lock)
[[ $commit =~ ^[0-9a-f]{40}$ && $source_url == https://github.com/gentoo/gentoo.git ]]
mkdir -- "$destination"
stage=stage3-amd64-systemd-20261129T170102Z.tar.xz
base=https://distfiles.gentoo.org/releases/amd64/autobuilds/20261129T170102Z
fingerprint=13EBBDBEDE7A12775DFDB1BABB572E0E2D182910
home=$(mktemp -d)
trap 'gpgconf --homedir "$home" --kill all >/dev/null 2>&1 || :; rm -rf -- "$home"' EXIT
gpg --homedir "$home" --no-default-keyring --keyring "$destination/gentoo.gpg" \
    --batch --keyserver hkps://keys.gentoo.org --recv-keys "$fingerprint"
gpg --homedir "$home" --no-default-keyring --keyring "$destination/gentoo.gpg" \
    --batch --export "$fingerprint" > "$destination/gentoo-release.gpg"
for file in "$stage.asc" "$stage"; do
    curl --proto '=https' --proto-redir '=https' --fail --location --silent --show-error \
        --retry 2 --output "$destination/$file" "$base/$file"
done
gpgv --keyring "$destination/gentoo-release.gpg" --status-fd 1 "$destination/$stage.asc" "$destination/$stage" |
    awk -v fp="$fingerprint" '$2=="VALIDSIG" && ($3==fp || $NF==fp) {++n} END {exit n!=1}'
printf '%s  %s\n' b2005ed64d69bbb7e7e4412e2307aad4549f7cbe1ea6863ac46bcbf1cd64cc34 "$destination/$stage" |
    sha256sum --strict -c -
git init -q "$destination/gentoo"
git -C "$destination/gentoo" fetch --depth 1 --no-tags "$source_url" "$commit"
[[ $(git -C "$destination/gentoo" rev-parse FETCH_HEAD) == "$commit" ]]
git -C "$destination/gentoo" -c core.autocrlf=false checkout --detach --quiet "$commit"
timestamp="$destination/gentoo/metadata/timestamp.commit"
if [[ -f $timestamp ]]; then
    read -r stamped _ < "$timestamp"
    [[ $stamped == "$commit" ]]
else
    printf '%s\n' "$commit" > "$timestamp"
fi
python3 build/live-package-lock.py sources "$destination/gentoo"
deb=squashfs-tools_4.6.1-1build1_amd64.deb
curl --proto '=https' --proto-redir '=https' --fail --location --silent --show-error \
    --retry 2 --output "$destination/$deb" "https://archive.ubuntu.com/ubuntu/pool/main/s/squashfs-tools/$deb"
printf '%s  %s\n' 87fae263846bab255d4a51ad9fc623685497ad830db60758dde39589c9fdadcb "$destination/$deb" |
    sha256sum --strict -c -
dpkg-deb -x "$destination/$deb" "$destination/ubuntu-squashfs"
source build/repack-installer-source.sh
prata_install_recovered_unsquashfs "$destination/ubuntu-squashfs/usr/bin/unsquashfs" "$destination"
{
    printf 'export STAGE3=%q\nGENTOO_KEYRING=%q\nGENTOO_REPO=%q\nPRATA_RECOVERED_UNSQUASHFS=%q\n' \
        "$destination/$stage" "$destination/gentoo-release.gpg" "$destination/gentoo" \
        "$destination/usr/libexec/prata-installer-tools/unsquashfs"
    printf 'export GENTOO_KEYRING GENTOO_REPO PRATA_RECOVERED_UNSQUASHFS\n'
    printf 'export PRATA_BOOT_MODE=uefi K3_EXPERIMENT=baseline\n'
    printf 'export CPU_FLAGS_X86=%q\n' 'aes avx avx2 bmi1 bmi2 f16c fma3 mmx mmxext pclmul popcnt rdrand sha sse sse2 sse3 sse4_1 sse4_2 sse4a ssse3 vpclmulqdq'
} > "$destination/prata-public.env"
printf 'Insumos públicos preparados. Carregue %q\n' "$destination/prata-public.env"
