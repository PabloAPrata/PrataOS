#!/usr/bin/env bash
# Replace only the faulty initramfs hook in signed media, in a new output area.
set +x
set -euo pipefail
source "$(dirname -- "$0")/../tests/personal/candidate-common.sh"
[[ $# == 2 && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: repack-live-verity.sh RUN PRIVATE_ENV'
check_destination
project=$(realpath -e -- "$ops/../..")
cd "$project"
source boot/secure-boot.sh
source build/uki-sections.sh
wrapper=$project/config/dracut/95prata-verity/prata-live-root.sh
source "$wrapper"
id=$1
envfile=$(realpath -e -- "$2")
[[ $envfile == /run/prata-signing.*/build.env && $(stat -c '%u:%a' "$envfile") == 0:600 &&
    $(stat -c '%u:%a' "${envfile%/*}") == 0:700 &&
    $(findmnt -T "$envfile" -nro FSTYPE) == tmpfs ]] || fail 'Use o PRIVATE_ENV root:0600 em tmpfs.'
source "$envfile"
if [[ -t 0 ]]; then GPG_TTY=$(tty); export GPG_TTY; fi
for tool in xorriso mcopy mmd mkfs.vfat ukify sbverify sbsign gpg gpgv objcopy cpio lsinitrd veritysetup blkid; do
    command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
done
candidate=$destination/candidates/$id
run=$destination/runs/$id
inputs=$run/inputs
[[ -f $run/test.ok && $(cat "$inputs/secure-boot") == signed ]]
old_commit=$(cat "$run/commit")
git_check=(git -c "safe.directory=$project")
new_commit=$("${git_check[@]}" rev-parse HEAD)
[[ $old_commit =~ ^[0-9a-f]{40}$ && $id == "${old_commit:0:12}".* &&
    -z $("${git_check[@]}" status --porcelain --untracked-files=normal) ]] ||
    fail 'Use o checkout limpo da correção e o RUN original.'
cert=$inputs/sb-efi.pem
stub=$inputs/sb-stub.efi
key=$(private_key "${SB_EFI_KEY:?Informe a chave original}" "$destination")
[[ $key == "${envfile%/*}/efi.key" ]]
public=$(openssl pkey -in "$key" -passin pass: -pubout)
[[ -n $public && $public == "$(openssl x509 -in "$cert" -pubkey -noout)" ]] ||
    fail 'A chave deve corresponder ao certificado EFI original.'
cmp "$cert" "$candidate/secure-boot-db.pem"
release_key=$(cat "$inputs/release-key")
[[ $release_key =~ ^[[:xdigit:]]{40}$ ]]
release_home=$(realpath -e -- "${RELEASE_GNUPGHOME:?Informe o GNUPGHOME da release}")
[[ $(stat -c '%u:%a' "$release_home") == 0:700 &&
    $release_home != "$destination/"* && $release_home != "$project/"* ]]
(
    cd "$candidate"
    gpgv --status-fd 1 --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${release_key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
    awk '$2 ~ /^\.\/(prata-personal-(live|recovery)\.iso|secure-boot-db\.pem|inputs\.sha256)$/ {
        print; ++seen[$2]; ++n
    } END {exit length(seen)!=4 || n!=4}' SHA256SUMS | sha256sum --strict -c -
)
(
    cd "$inputs"
    cmp SHA256SUMS "$candidate/inputs.sha256"
    awk '$2 ~ /^sb-(efi\.pem|stub\.efi)$/ {print; ++seen[$2]; ++n}
        END {exit length(seen)!=2 || n!=2}' SHA256SUMS | sha256sum --strict -c -
)
largest=0
total=0
for edition in live recovery; do
    size=$(stat -c %s "$candidate/prata-personal-$edition.iso")
    (( total += size ))
    if (( size > largest )); then largest=$size; fi
done
free=$(df -B1 --output=avail "$destination" | tail -n1)
(( free >= total + largest + 2 * 1024**3 )) || fail 'Sem espaço para as duas ISOs e a maior extração.'

work=$(mktemp -d "$destination/prata-live-repack.XXXXXXXX")
pending=$work/.pending
mkdir "$pending"
printf 'REPACK_ROOT=%s\n' "$work"
exec > >(tee -a "$work/repack.log") 2>&1
"${git_check[@]}" show "$old_commit:config/dracut/95prata-verity/prata-live-root.sh" > "$work/original-wrapper.sh"
if cmp -s "$wrapper" "$work/original-wrapper.sh"; then fail 'O checkout não contém a correção.'; fi
cp -- "$cert" "$pending/secure-boot-db.pem"
{
    printf 'source_run=%s\nsource_commit=%s\nrepack_commit=%s\n' "$id" "$old_commit" "$new_commit"
    sha256sum -- "$candidate/SHA256SUMS" "$wrapper"
} > "$pending/proveniencia.txt"

for edition in live recovery; do
    label=PRATA_${edition^^}
    original=$candidate/prata-personal-$edition.iso
    stage=$work/$edition
    tree=$stage/tree
    mkdir -p "$tree/LiveOS"
    xorriso -osirrox on -indev "$original" -extract /boot/efi.img "$stage/original.fat" \
        -extract /LiveOS/squashfs.img "$tree/LiveOS/squashfs.img" \
        -extract /LiveOS/squashfs.verity "$tree/LiveOS/squashfs.verity"
    mcopy -i "$stage/original.fat" ::/EFI/BOOT/BOOTX64.EFI "$stage/original.efi"
    verify_efi "$cert" "$stage/original.efi"
    prata_dump_uki_sections "$stage/original.efi" "$stage" \
        ".linux=$stage/kernel" ".initrd=$stage/initrd" ".cmdline=$stage/cmdline" \
        ".uname=$stage/uname" ".osrel=$stage/os-release"
    release=$(tr -d '\000' < "$stage/uname")
    [[ $release == "$(cat "$run/kernel/k0.release")" ]]
    cmdline=$(tr -d '\000' < "$stage/cmdline")
    params=$(prata_read_live_parameters <<< "$cmdline")
    read -r found_label hash <<< "$params"
    [[ $found_label == "$label" && " $cmdline " == *' module.sig_enforce=1 '* &&
        " $cmdline " == *' lockdown=integrity '* && " $cmdline " == *' rd.shell=0 '* &&
        " $cmdline " == *' rd.emergency=halt '* ]]
    veritysetup verify "$tree/LiveOS/squashfs.img" "$tree/LiveOS/squashfs.verity" "$hash"

    lsinitrd "$stage/initrd" > "$stage/initrd.list"
    hook=$(awk '$NF ~ /^(usr\/)?s?bin\/dmsquash-live-root$/ {print $NF; ++n} END{exit n!=1}' "$stage/initrd.list")
    lsinitrd -f "$hook" "$stage/initrd" > "$stage/embedded-wrapper.sh"
    cmp "$work/original-wrapper.sh" "$stage/embedded-wrapper.sh"
    install -Dm755 -- "$wrapper" "$stage/overlay/$hook"
    (cd "$stage/overlay"; printf '%s\0' "$hook" | cpio --null -o -H newc --quiet) > "$stage/wrapper.cpio"
    [[ $(cpio -it --quiet < "$stage/wrapper.cpio") == "$hook" ]]
    cp --reflink=auto -- "$stage/initrd" "$stage/fixed.initrd"
    size=$(stat -c %s "$stage/initrd")
    pad=$(((4 - size % 4) % 4))
    if (( pad )); then head -c "$pad" /dev/zero >> "$stage/fixed.initrd"; fi
    cat "$stage/wrapper.cpio" >> "$stage/fixed.initrd"

    ukify build --config=/dev/null --stub="$stub" --linux="$stage/kernel" --initrd="$stage/fixed.initrd" \
        --uname="$release" --os-release="@$stage/os-release" --cmdline="$cmdline" --output="$stage/unsigned.efi"
    sign_efi "$cert" "$key" "$stage/unsigned.efi" "$stage/fixed.efi"
    prata_dump_uki_sections "$stage/fixed.efi" "$stage" \
        ".linux=$stage/signed.kernel" ".initrd=$stage/signed.initrd" ".cmdline=$stage/signed.cmdline"
    cmp "$stage/kernel" "$stage/signed.kernel"
    cmp "$stage/cmdline" "$stage/signed.cmdline"
    cmp "$stage/fixed.initrd" "$stage/signed.initrd"
    cmp -n "$size" "$stage/initrd" "$stage/signed.initrd"
    tail -c "+$((size + pad + 1))" "$stage/signed.initrd" | cmp - "$stage/wrapper.cpio"
    (
        cd "$tree/LiveOS"
        sha256sum squashfs.img squashfs.verity
    ) > "$pending/$edition-liveos.sha256"
    output=$pending/prata-personal-$edition.iso
    bash build/pack-secure-iso.sh "$tree" "$label" "$stage/fixed.efi" "$output"
    [[ $(blkid -p -s LABEL -o value "$output") == "$label" &&
        $(blkid -p -s TYPE -o value "$output") == iso9660 ]]
    xorriso -indev "$output" -report_el_torito plain > "$stage/el-torito.log" 2>&1
    grep -Eq 'El Torito boot img.*UEFI[[:space:]]+y' "$stage/el-torito.log"
    # Only discard the temporary extracted copies to check the ISO read-back.
    rm -- "$tree/LiveOS/squashfs.img" "$tree/LiveOS/squashfs.verity"
    xorriso -osirrox on -indev "$output" -extract /boot/efi.img "$stage/read-back.fat" \
        -extract /LiveOS/squashfs.img "$tree/LiveOS/squashfs.img" \
        -extract /LiveOS/squashfs.verity "$tree/LiveOS/squashfs.verity"
    mcopy -i "$stage/read-back.fat" ::/EFI/BOOT/BOOTX64.EFI "$stage/read-back.efi"
    cmp "$stage/fixed.efi" "$stage/read-back.efi"
    verify_efi "$cert" "$stage/read-back.efi"
    (cd "$tree/LiveOS"; sha256sum --strict -c "$pending/$edition-liveos.sha256")
    veritysetup verify "$tree/LiveOS/squashfs.img" "$tree/LiveOS/squashfs.verity" "$hash"
    rm -- "$tree/LiveOS/squashfs.img" "$tree/LiveOS/squashfs.verity"
done
(
    cd "$pending"
    find . -maxdepth 1 -type f -print0 | sort -z | xargs -0 sha256sum > "$work/SHA256SUMS"
    mv -- "$work/SHA256SUMS" SHA256SUMS
    gpg --batch --homedir "$release_home" --local-user "$release_key" --detach-sign SHA256SUMS
    gpgv --status-fd 1 --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${release_key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
    sha256sum --strict -c SHA256SUMS
)
mv -T -- "$pending" "$work/output"
printf 'REPACK_OK=%s\n' "$work/output"
