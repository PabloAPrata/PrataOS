#!/usr/bin/env bash
# Resume the signature of a completed Live refresh inside the private build VM.
set +x
set -Eeuo pipefail
[[ $# == 3 ]] || { echo 'Uso: finalize-signed-live-config.sh RUN CANDIDATA REEMPACOTAMENTO'; exit 2; }
source tests/personal/candidate-common.sh
check_destination
source build/uki-sections.sh
source build/repack-installer-source.sh
source config/dracut/95prata-verity/prata-live-root.sh

id=$1
previous=$(qa_candidate "$id" "$2")
qa_recovered_candidate "$id" "$previous" || fail 'Informe a candidata recuperada de origem.'
run=$(realpath -e -- "$3")
export run
[[ $run =~ ^"$destination"/prata-installer-repack\.[[:alnum:]]{8}$ &&
    $(stat -c '%u:%a' "$run") == 0:700 && ! -e $run/candidate && ! -L $run/candidate ]]
for dir in output inputs logs media media/secure-live media/secure-recovery media/live media/live/LiveOS; do
    [[ -d $run/$dir && ! -L $run/$dir ]]
done

fingerprint=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
ring=$previous/release.gpg
verify() {
    gpgv --status-fd 1 --keyring "$ring" "$1" "$2" |
        awk -v fp="$fingerprint" '$2=="VALIDSIG" && $3==fp {++ok} END {exit ok!=1}'
}
verify "$previous/SHA256SUMS.sig" "$previous/SHA256SUMS"
(
    cd "$previous"
    awk '$2=="./prata-personal-live.iso" {print; ++n} END {exit n!=1}' SHA256SUMS |
        sha256sum --strict -c -
)
out=$run/output
leafs=(k0.release k3.release kernels-preservados.sha256 prata-personal-{live,recovery}.iso
    proveniencia.txt release.gpg reused-live-binpkgs.txt reused-live-source-build.txt
    reused-live-source.sha256 reused-live-source.sha256.sig secure-boot-db.pem target.squashfs)
(
    cd -- "$out"
    for leaf in "${leafs[@]}" SHA256SUMS; do [[ -f $leaf && ! -L $leaf ]]; done
    for leaf in "${leafs[@]}"; do
        case $leaf in prata-personal-live.iso|proveniencia.txt) continue ;; esac
        # Match the authenticated source hashes before verifying the staged manifest.
        line=$(awk -v name="./$leaf" '$2==name {print; ++n} END {exit n!=1}' "$previous/SHA256SUMS")
        grep -Fxq -- "$line" SHA256SUMS
    done
    diff -u <(printf './%s\n' "${leafs[@]}" | sort) <(awk '{print $2}' SHA256SUMS | sort)
    sha256sum --strict -c SHA256SUMS
)
source_hash=$(sha256sum < "$previous/SHA256SUMS")
grep -Fxq "source_run=$id" "$out/proveniencia.txt"
grep -Fxq "previous_signed_manifest_sha256=${source_hash%% *}" "$out/proveniencia.txt"
cmp "$ring" "$run/inputs/release.gpg"
cert=$out/secure-boot-db.pem
cmp "$cert" "$run/inputs/sb-efi.pem"
grep -Fxq signed "$run/inputs/secure-boot"

scratch=$(mktemp -d "$run/finalize.XXXXXXXX")
trap 'rm -f -- "$scratch"/{esp.img,previous.efi,live.efi,old-kernel,old-initrd,old-osrel,new-kernel,new-initrd,new-osrel,cmdline,manifest.sig}; rmdir -- "$scratch"' EXIT
read_uki() {
    xorriso -osirrox on -indev "$1" -overwrite on -extract /boot/efi.img "$scratch/esp.img"
    mcopy -i "$scratch/esp.img" ::/EFI/BOOT/BOOTX64.EFI "$2"
    sbverify --cert "$cert" "$2"
}
read_uki "$previous/prata-personal-live.iso" "$scratch/previous.efi"
read_uki "$out/prata-personal-live.iso" "$scratch/live.efi"
cmp "$scratch/live.efi" "$run/media/secure-live/BOOTX64.EFI"
prata_dump_uki_sections "$scratch/previous.efi" "$scratch" \
    ".linux=$scratch/old-kernel" ".initrd=$scratch/old-initrd" ".osrel=$scratch/old-osrel"
prata_dump_uki_sections "$scratch/live.efi" "$scratch" \
    ".linux=$scratch/new-kernel" ".initrd=$scratch/new-initrd" ".osrel=$scratch/new-osrel" ".cmdline=$scratch/cmdline"
for section in kernel initrd osrel; do cmp "$scratch/old-$section" "$scratch/new-$section"; done
parameters=$(prata_read_uki_live_parameters "$scratch/cmdline")
read -r label hash <<< "$parameters"
[[ $label == PRATA_LIVE ]]
tree=$run/media/live/LiveOS
prata_compare_iso_member "$out/prata-personal-live.iso" /LiveOS/squashfs.img "$tree/squashfs.img"
prata_compare_iso_member "$out/prata-personal-live.iso" /LiveOS/squashfs.verity "$tree/squashfs.verity"
veritysetup verify "$tree/squashfs.img" "$tree/squashfs.verity" "$hash"

if [[ ! -e $run/kernel ]]; then mkdir "$run/kernel"; fi
[[ -d $run/kernel && ! -L $run/kernel ]]
for leaf in k0.release k3.release; do
    [[ ! -L $run/kernel/$leaf ]]
    install -m600 "$out/$leaf" "$run/kernel/$leaf"
done
printf 'REPACK_FASE=validação estática final\n'
bash build/check-personal-media-layout.sh
[[ ! -L $out/SHA256SUMS.sig ]]
if [[ -e $out/SHA256SUMS.sig ]]; then
    verify "$out/SHA256SUMS.sig" "$out/SHA256SUMS"
else
    home=$(realpath -e -- "${RELEASE_GNUPGHOME:?Informe o GNUPGHOME da release}")
    [[ $home == /run/prata-signing.*/* && $(stat -c '%u:%a' "$home") == 0:700 &&
        $(findmnt -T "$home" -nro FSTYPE) == tmpfs ]]
    GPG_TTY=$(tty)
    [[ $GPG_TTY == /dev/* && $GPG_TTY != /dev/tty && -c $GPG_TTY ]] ||
        fail 'Abra a assinatura no terminal serial ou em outro TTY interativo.'
    export GPG_TTY
    gpg-connect-agent --homedir "$home" UPDATESTARTUPTTY /bye >/dev/null
    printf 'REPACK_FASE=Pinentry do manifesto final\n'
    gpg --no-options --homedir "$home" --pinentry-mode default --local-user "$fingerprint!" \
        --output "$scratch/manifest.sig" --detach-sign "$out/SHA256SUMS"
    verify "$scratch/manifest.sig" "$out/SHA256SUMS"
    mv -T -- "$scratch/manifest.sig" "$out/SHA256SUMS.sig"
fi
mv -T -- "$out" "$run/candidate"
printf 'REPACK_INSTALADOR=OK CANDIDATE=%s\n' "$run/candidate"
