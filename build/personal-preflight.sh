#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make preflight}"
for cmd in capsh unshare mount chroot gpg gpgv tar rsync zstd lsinitrd gcc g++ ld make bc flex bison readelf pahole xz patch \
    cpuid2cpuflags mksquashfs unsquashfs xorriso depmod modinfo modprobe glib-compile-schemas python3 openssl systemctl objcopy ldconfig; do
    command -v "$cmd" >/dev/null || { echo "Ferramenta ausente: $cmd"; exit 1; }
done
if [[ ${SECURE_BOOT:-off} == off ]]; then
    for cmd in grub-script-check grub-mkrescue; do
        command -v "$cmd" >/dev/null || { echo "Ferramenta ausente: $cmd"; exit 1; }
    done
    [[ -n $(find /usr/share/catalyst -path '*/support/create-iso.sh' -type f -print -quit) ]]
fi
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
[[ -d ${GENTOO_REPO:?Informe GENTOO_REPO} ]]
inputs=$run/inputs
case "${PRATA_NETWORK_POLICY:-fetch}" in fetch|offline) ;; *) exit 2 ;; esac
printf '%s\n' "${PRATA_NETWORK_POLICY:-fetch}" > "$inputs/network-policy"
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
bash build/secure-boot-inputs.sh
if [[ $(cat "$inputs/secure-boot") == uefi ]]; then
    [[ -z ${PRATA_REFERENCE_ARCHIVE:-}${PRATA_REFERENCE_CANDIDATE:-}${PRATA_EXTRA_TARGET_ATOMS:-} &&
        -z ${SB_REUSE_CANDIDATE:-}${SB_REUSE_LIVE:-}${SB_REUSE_RECOVERY:-} ]]
    [[ $(cat "$inputs/nvidia-policy") == private && $(cat "$inputs/k3-experiment") == baseline ]] || {
        echo 'O inventário UEFI exige K3 baseline e confirmação da licença NVIDIA.' >&2
        exit 1
    }
    k0=6.18.65-gentoo-dist-bin
    k0source=/usr/src/linux-$k0
    [[ -d /var/db/pkg/sys-kernel/gentoo-kernel-bin-6.18.65 && -d /usr/lib/modules/$k0 &&
        -s $k0source/arch/x86/boot/bzImage ]] || {
        echo 'Instale gentoo-kernel-bin-6.18.65 com -generic-uki no host da construção.' >&2
        exit 1
    }
    install -Dm644 "$k0source/arch/x86/boot/bzImage" "$inputs/k0-vmlinuz"
    install -Dm644 "$k0source/.config" "$inputs/k0-config"
    tar -C /usr/lib/modules --zstd -cf "$inputs/k0-modules.tar.zst" "$k0"
    cp -- manifests/live-uefi-20261213/k3.config "$inputs/k3.config"
    source build/repack-installer-source.sh
    prata_check_squashfs_zstd || { echo 'Instale squashfs-tools com suporte a Zstandard no host.' >&2; exit 1; }
    prata_install_recovered_unsquashfs "${PRATA_RECOVERED_UNSQUASHFS:?Informe o unsquashfs público autenticado}" "$inputs"
    mv "$inputs/usr/libexec/prata-installer-tools/unsquashfs" "$inputs/live-unsquashfs"
else
    [[ -d ${KERNEL_ARCHIVES:?Informe KERNEL_ARCHIVES} ]]
    for kernel in k0 k1 k2; do
        cp --reflink=auto -- "$KERNEL_ARCHIVES/$kernel.tar.zst" "$inputs/"
    done
fi
if [[ -n ${PRATA_BINPKG_TRUST:-} ]]; then
    trust=$(realpath -e -- "$PRATA_BINPKG_TRUST")
    mkdir "$inputs/binpkg-trust"
    [[ -f $trust/trustdb.gpg && ( -f $trust/pubring.kbx || -f $trust/pubring.gpg ) ]]
    for file in pubring.gpg pubring.kbx trustdb.gpg; do
        [[ ! -L $trust/$file ]]
        [[ ! -f $trust/$file ]] || install -m600 -- "$trust/$file" "$inputs/binpkg-trust/$file"
    done
    (cd "$inputs/binpkg-trust"; sha256sum -- * > ../binpkg-trust.sha256)
fi
if [[ -n ${PRATA_EXTRA_TARGET_ATOMS:-} ]]; then
    # Exact additional CPVs resolved in the approved reconstruction plan.
    awk 'NF!=1 || $1 !~ /^=[[:alnum:]_+-]+\/[[:alnum:]_.+-]+-[0-9][[:alnum:]_.+-]*$/ {exit 1}
         {print $1}' "$PRATA_EXTRA_TARGET_ATOMS" > "$inputs/extra-target-atoms"
fi
if [[ -n ${PRATA_DISTFILES_BUNDLE:-} ]]; then
    bash build/import-personal-distfiles.sh "$PRATA_DISTFILES_BUNDLE"
fi
[[ -z ${PRATA_REFERENCE_ARCHIVE:-} || -z ${PRATA_REFERENCE_CANDIDATE:-} ]]
if [[ -n ${PRATA_REFERENCE_ARCHIVE:-} ]]; then
    bash build/check-reference-inputs.sh --archive "$PRATA_REFERENCE_ARCHIVE"
elif [[ -n ${PRATA_REFERENCE_CANDIDATE:-} ]]; then
    bash build/check-reference-inputs.sh "$PRATA_REFERENCE_CANDIDATE"
fi
{
    uname -smr
    for tool in gcc ld pahole zstd mksquashfs; do "$tool" --version | sed -n '1p'; done
} > "$inputs/host-tools.txt"
(
    cd "$inputs"
    if [[ $(cat secure-boot) == uefi ]]; then
        kernel_inputs=(k0-vmlinuz k0-config k0-modules.tar.zst k3.config live-unsquashfs)
    else
        sed 's#  artifacts/kernels/#  #' "$project/manifests/fase-04-kernels-sha256.txt" | sha256sum --strict -c -
        kernel_inputs=(k?.tar.zst)
    fi
    sha256sum stage3 stage3.asc gentoo.gpg release.gpg release-key cpu-flags nvidia-policy k3-experiment repository.sha256 "${kernel_inputs[@]}" secure-boot > SHA256SUMS
    if [[ $(cat secure-boot) != off ]]; then sha256sum sb-* >> SHA256SUMS; fi
    sha256sum host-tools.txt network-policy >> SHA256SUMS
    for file in binpkg-trust.sha256 extra-target-atoms; do
        [[ ! -f $file ]] || sha256sum "$file" >> SHA256SUMS
    done
    for file in reference-*-packages.tsv reference-world; do
        [[ ! -f $file ]] || sha256sum "$file" >> SHA256SUMS
    done
)
