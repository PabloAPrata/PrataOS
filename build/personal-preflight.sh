#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make preflight}"
for cmd in capsh unshare mount chroot gpg gpgv tar rsync zstd dracut lsinitrd gcc g++ ld make bc flex bison readelf pahole xz patch \
    cpuid2cpuflags grub-script-check grub-mkrescue mksquashfs unsquashfs xorriso depmod modinfo glib-compile-schemas; do
    command -v "$cmd" >/dev/null || { echo "Ferramenta ausente: $cmd"; exit 1; }
done
unshare --mount --pid --fork --kill-child --propagation private true
unshare --net true
[[ $(df -B1 --output=avail "$base" | tail -1) -ge $((180 * 1024**3)) ]] || {
    echo 'Reserve 180 GiB livres, incluindo 40 GiB de margem.'
    exit 1
}
[[ ${NVIDIA_LICENSE:-none} =~ ^(none|private)$ ]]
[[ ${K3_EXPERIMENT:-baseline} =~ ^(baseline|hz1000|preempt|generic)$ ]]
[[ ${RELEASE_KEY:-} =~ ^[A-Fa-f0-9]{40}$ ]]
[[ -d ${RELEASE_GNUPGHOME:?Informe RELEASE_GNUPGHOME} ]]
[[ -f ${RELEASE_KEYRING:?Informe o keyring público da release} ]]
[[ -f ${STAGE3:?Informe STAGE3} && -f $STAGE3.asc && -f ${GENTOO_KEYRING:?Informe GENTOO_KEYRING} ]]
[[ -d ${GENTOO_REPO:?Informe GENTOO_REPO} && -d ${KERNEL_ARCHIVES:?Informe KERNEL_ARCHIVES} ]]
inputs=$run/inputs
printf '%s\n' "$COMMIT" > "$run/commit"
snapshot=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\)$/\1/p' manifests/gentoo-repository.lock)
[[ $snapshot =~ ^[0-9a-f]{40}$ ]]
rsync -a --exclude='/.git' -- "$GENTOO_REPO/" "$inputs/gentoo/"
read -r actual _ < "$inputs/gentoo/metadata/timestamp.commit"
[[ $snapshot == "$actual" ]] || { echo "Snapshot esperado $snapshot, encontrado $actual"; exit 1; }
(cd "$inputs/gentoo"; find . -type f -print0 | sort -z | xargs -0 sha256sum) | sha256sum > "$inputs/repository.sha256"
cp --reflink=auto -- "$STAGE3" "$inputs/stage3"
cp -- "$STAGE3.asc" "$inputs/stage3.asc"
cp -- "$GENTOO_KEYRING" "$inputs/gentoo.gpg"
fingerprint=13EBBDBEDE7A12775DFDB1BABB572E0E2D182910
gpgv --keyring "$inputs/gentoo.gpg" --status-fd 1 "$inputs/stage3.asc" "$inputs/stage3" |
    awk -v key="$fingerprint" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END{exit !ok}'
cp -- "$RELEASE_KEYRING" "$inputs/release.gpg"
primary=$(gpg --batch --with-colons --show-keys "$inputs/release.gpg" |
    awk -F: '$1=="pub" {first=1} $1=="fpr" && first {print $10; first=0}')
[[ $primary == "${RELEASE_KEY^^}" ]] || { echo 'O keyring deve conter apenas a chave pública informada.'; exit 1; }
printf '%s\n' "$RELEASE_KEY" > "$inputs/release-key"
printf '%s\n' "${NVIDIA_LICENSE:-none}" > "$inputs/nvidia-policy"
printf '%s\n' "${K3_EXPERIMENT:-baseline}" > "$inputs/k3-experiment"
host_flags=$(cpuid2cpuflags | sed -nE 's@^(\*/\*[[:space:]]+)?CPU_FLAGS_X86:[[:space:]]*@@p')
flags=${CPU_FLAGS_X86:-$host_flags}
[[ $flags =~ ^[a-z0-9_]+(\ [a-z0-9_]+)*$ ]]
for flag in $flags; do
    [[ " $host_flags " == *" $flag "* ]] || { echo "Flag ausente no host: $flag"; exit 1; }
done
printf '%s\n' "$flags" > "$inputs/cpu-flags"
for kernel in k0 k1 k2; do
    cp --reflink=auto -- "$KERNEL_ARCHIVES/$kernel.tar.zst" "$inputs/"
done
bash build/secure-boot-inputs.sh
(
    cd "$inputs"
    sed 's#  artifacts/kernels/#  #' "$project/manifests/fase-04-kernels-sha256.txt" | sha256sum --strict -c -
    sha256sum stage3 stage3.asc gentoo.gpg release.gpg release-key cpu-flags nvidia-policy k3-experiment repository.sha256 k?.tar.zst secure-boot > SHA256SUMS
    if [[ $(cat secure-boot) == signed ]]; then sha256sum sb-* >> SHA256SUMS; fi
)
