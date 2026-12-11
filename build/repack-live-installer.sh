#!/usr/bin/env bash
# Reuse the authenticated Stage4 and signed K0 from the source candidate.
set +x
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../tests/personal/candidate-common.sh"
[[ $# == 2 && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: repack-live-installer.sh RUN PRIVATE_ENV'
check_destination
project=$(realpath -e -- "$ops/../..")
cd "$project"
source boot/secure-boot.sh
source build/uki-sections.sh
source config/dracut/95prata-verity/prata-live-root.sh

id=$1
original=$destination/runs/$id
candidate=$destination/candidates/$id
envfile=$(realpath -e -- "$2")
[[ $envfile == /run/prata-signing.*/build.env && $(stat -c '%u:%a' "$envfile") == 0:600 &&
    $(stat -c '%u:%a' "${envfile%/*}") == 0:700 &&
    $(findmnt -T "$envfile" -nro FSTYPE) == tmpfs ]] || fail 'Use o PRIVATE_ENV root:0600 em tmpfs.'
source "$envfile"
source_inputs=$original/inputs
[[ -f $original/test.ok && $(cat "$source_inputs/secure-boot") == signed ]]
git_check=(git -c "safe.directory=$project")
commit=$("${git_check[@]}" rev-parse HEAD)
[[ -z $("${git_check[@]}" status --porcelain --untracked-files=normal) ]] ||
    fail 'Use um checkout limpo da revisão do instalador.'
for tool in xorriso mcopy mkfs.vfat ukify sbverify sbsign gpg gpgv objcopy lsinitrd \
    veritysetup blkid unsquashfs mksquashfs; do
    command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
done
cert=$source_inputs/sb-efi.pem
key=$(private_key "${SB_EFI_KEY:?Informe a chave original}" "$destination")
[[ $key == "${envfile%/*}/efi.key" ]]
[[ $(openssl pkey -in "$key" -passin pass: -pubout) == "$(openssl x509 -in "$cert" -pubkey -noout)" ]]
release_key=$(cat "$source_inputs/release-key")
[[ $release_key =~ ^[[:xdigit:]]{40}$ ]]
release_home=$(realpath -e -- "${RELEASE_GNUPGHOME:?Informe o GNUPGHOME da release}")
[[ $(stat -c '%u:%a' "$release_home") == 0:700 &&
    $release_home != "$destination/"* && $release_home != "$project/"* ]]
if [[ -t 0 ]]; then GPG_TTY=$(tty); export GPG_TTY; fi
validate_release_signature() {
    gpgv --status-fd 1 --keyring "$source_inputs/release.gpg" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${release_key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
}
(
    cd "$candidate"
    validate_release_signature
    awk '$2 ~ /^\.\/(prata-personal-(live|recovery)\.iso|target\.squashfs|secure-boot-db\.pem|inputs\.sha256)$/ {
        print; ++seen[$2]; ++n
    } END {exit length(seen)!=5 || n!=5}' SHA256SUMS | sha256sum --strict -c -
)
(
    cd "$source_inputs"
    cmp SHA256SUMS "$candidate/inputs.sha256"
    awk '$2 ~ /^sb-(efi\.pem|stub\.efi)$/ {print; ++seen[$2]; ++n}
        END {exit length(seen)!=2 || n!=2}' SHA256SUMS | sha256sum --strict -c -
)
cmp "$candidate/secure-boot-db.pem" "$cert"
required=$(du -cb -- "$candidate/"prata-personal-{live,recovery}.iso | awk 'END {print $1}')
free=$(df -B1 --output=avail "$destination" | tail -n 1)
((free >= required * 4 + 8 * 1024**3)) || fail 'Espaço insuficiente para extrair e reempacotar as mídias.'

run=$(mktemp -d "$destination/prata-installer-repack.XXXXXXXX")
export run
export SB_EFI_KEY="$key"
mkdir -p "$run"/{roots,kernel,logs,media,inputs,output}
printf 'REPACK_ROOT=%s\n' "$run"
exec > >(tee -a "$run/repack.log") 2>&1
for file in secure-boot release.gpg sb-efi.pem sb-stub.efi; do
    cp -- "$source_inputs/$file" "$run/inputs/"
done
cp -- "$original/kernel/k0.release" "$run/kernel/"
cp --reflink=auto -- "$candidate/target.squashfs" "$run/output/"
cp -- "$cert" "$run/output/secure-boot-db.pem"
{
    printf 'source_run=%s\nsource_commit=%s\nmedia_commit=%s\n' "$id" "$(cat "$original/commit")" "$commit"
    sha256sum -- "$candidate/SHA256SUMS"
} > "$run/output/proveniencia.txt"

for edition in live recovery; do
    stage=$run/media/source-$edition
    root=$run/roots/$edition
    label=PRATA_${edition^^}
    mkdir "$stage"
    xorriso -osirrox on -indev "$candidate/prata-personal-$edition.iso" \
        -extract /boot/efi.img "$stage/esp" -extract /LiveOS/squashfs.img "$stage/squashfs" \
        -extract /LiveOS/squashfs.verity "$stage/verity"
    mcopy -i "$stage/esp" ::/EFI/BOOT/BOOTX64.EFI "$stage/uki"
    verify_efi "$cert" "$stage/uki"
    prata_dump_uki_sections "$stage/uki" "$stage" \
        ".linux=$stage/kernel" ".cmdline=$stage/cmdline" ".osrel=$stage/os-release"
    params=$(tr -d '\000' < "$stage/cmdline" | prata_read_live_parameters)
    read -r found_label hash <<< "$params"
    [[ $found_label == "$label" ]]
    veritysetup verify "$stage/squashfs" "$stage/verity" "$hash"
    unsquashfs -processors 4 -d "$root" "$stage/squashfs"
    cmp "$stage/kernel" "$root/boot/vmlinuz-$(cat "$run/kernel/k0.release")"
    if [[ $edition == live ]]; then
        payload=$root/opt/prataos/payload
        bash installer/verify-payload.sh "$payload" "$run/inputs/release.gpg"
        cmp "$payload/target.squashfs" "$run/output/target.squashfs"
        bash build/apply-live-installer.sh "$root"
    else
        printf 'prataos-recovery\n' > "$root/etc/hostname"
    fi
    rm -- "$stage/squashfs" "$stage/verity"
    bash build/secure-boot-media.sh "$edition" "$stage/os-release"
    uki=$run/media/secure-$edition/BOOTX64.EFI
    prata_dump_uki_sections "$uki" "$stage" ".linux=$stage/new-kernel" ".osrel=$stage/new-os-release"
    cmp "$stage/new-kernel" "$stage/kernel"
    cmp "$stage/new-os-release" "$stage/os-release"
    iso=$run/output/prata-personal-$edition.iso
    [[ $(blkid -p -s TYPE -o value "$iso") == iso9660 &&
        $(blkid -p -s LABEL -o value "$iso") == "$label" ]]
    xorriso -osirrox on -indev "$iso" -extract /LiveOS/squashfs.img "$stage/readback.squashfs" \
        -extract /LiveOS/squashfs.verity "$stage/readback.verity"
    cmp "$stage/readback.squashfs" "$run/media/$edition/LiveOS/squashfs.img"
    cmp "$stage/readback.verity" "$run/media/$edition/LiveOS/squashfs.verity"
    rm -- "$stage/readback.squashfs" "$stage/readback.verity"
done
(
    cd "$run/output"
    find . -maxdepth 1 -type f -print0 | sort -z | xargs -0 sha256sum > "$run/SHA256SUMS"
    mv -- "$run/SHA256SUMS" SHA256SUMS
    gpg --batch --homedir "$release_home" --local-user "$release_key" --detach-sign SHA256SUMS
    validate_release_signature
    sha256sum --strict -c SHA256SUMS
)
bash build/check-personal-media.sh
mv -T -- "$run/output" "$run/candidate"
printf 'REPACK_INSTALADOR=OK CANDIDATE=%s\n' "$run/candidate"
