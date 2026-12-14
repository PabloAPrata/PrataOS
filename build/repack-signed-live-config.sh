#!/usr/bin/env bash
# Rebuild only the Live when the signed candidate needs installer config changes.

prata_repack_signed_live_config() {
    local previous live_iso dir tree hash old_hash parameters label cmdline stub section
    local edition path digest
    local -a retained=(
        k0.release k3.release kernels-preservados.sha256 prata-personal-recovery.iso
        proveniencia.txt release.gpg reused-live-binpkgs.txt reused-live-source-build.txt
        reused-live-source.sha256 reused-live-source.sha256.sig secure-boot-db.pem target.squashfs
    )
    previous=$(qa_candidate "$id" "$1")
    qa_recovered_candidate "$id" "$previous" || fail 'A origem precisa ser uma candidata recuperada.'
    [[ ! -L $previous/SHA256SUMS && ! -L $previous/SHA256SUMS.sig ]]
    (
        cd -- "$previous"
        validate_release_signature "$source_inputs/release.gpg"
        for path in "${retained[@]}" prata-personal-live.iso; do
            [[ -f $path && ! -L $path ]]
            awk -v path="./$path" '$2==path {print; ++n} END {exit n!=1}' SHA256SUMS |
                sha256sum --strict -c -
        done
    )
    cmp "$previous/secure-boot-db.pem" "$cert"
    cmp "$previous/release.gpg" "$source_inputs/release.gpg"

    run=$(mktemp -d "$destination/prata-installer-repack.XXXXXXXX")
    export run
    printf 'REPACK_ROOT=%s\n' "$run"
    mkdir -p "$run"/{inputs,kernel,logs,output,roots/live,media/live/LiveOS,media/secure-live,media/secure-recovery}
    exec > >(tee -a "$run/repack.log") 2>&1
    for path in "${retained[@]}"; do
        cp --reflink=auto -- "$previous/$path" "$run/output/"
    done
    cp -- "$run/output/"{k0,k3}.release "$run/kernel/"
    install -m644 "$cert" "$run/inputs/sb-efi.pem"
    install -m644 "$source_inputs/release.gpg" "$run/inputs/release.gpg"
    printf '%s\n' "$uefi_only" > "$run/inputs/secure-boot"
    digest=$(sha256sum < "$previous/SHA256SUMS")
    sed -i '/^media_commit=/d' "$run/output/proveniencia.txt"
    printf 'media_commit=%s\nprevious_signed_manifest_sha256=%s\nboot_policy=%s\n' \
        "$commit" "${digest%% *}" "$uefi_only" >> "$run/output/proveniencia.txt"

    repack_phase 'validação das UKIs da candidata assinada'
    for edition in live recovery; do
        dir=$run/media/secure-$edition
        xorriso -osirrox on -indev "$previous/prata-personal-$edition.iso" -extract /boot/efi.img "$dir/esp.img"
        mcopy -i "$dir/esp.img" ::/EFI/BOOT/BOOTX64.EFI "$dir/BOOTX64.EFI"
        verify_efi "$cert" "$dir/BOOTX64.EFI"
    done
    live_iso=$previous/prata-personal-live.iso
    dir=$run/media/secure-live
    tree=$run/media/live/LiveOS
    xorriso -osirrox on -indev "$live_iso" \
        -extract /LiveOS/squashfs.img "$dir/source.squashfs" \
        -extract /LiveOS/squashfs.verity "$dir/source.verity"
    prata_dump_uki_sections "$dir/BOOTX64.EFI" "$dir" \
        ".linux=$dir/kernel" ".initrd=$dir/initrd" ".osrel=$dir/os-release" ".cmdline=$dir/cmdline"
    parameters=$(prata_read_uki_live_parameters "$dir/cmdline")
    read -r label hash <<< "$parameters"
    [[ $label == PRATA_LIVE ]]

    repack_phase 'reempacotamento da configuração do Calamares'
    unshare --mount --propagation private bash -Eeuo pipefail -s -- "$dir" "$tree" "$hash" "$uefi_only" <<'LIVE'
dir=$1 tree=$2 hash=$3 boot_policy=$4
root=$run/roots/live
lower=$run/roots/source
mapper=prata-config-${run##*.}
cleanup() {
    local rc=$?
    if mountpoint -q "$root"; then umount -- "$root" || exit 1; fi
    if mountpoint -q "$lower"; then umount -- "$lower" || exit 1; fi
    if [[ -e /dev/mapper/$mapper ]]; then veritysetup close "$mapper" || exit 1; fi
    return "$rc"
}
trap cleanup EXIT
mkdir "$lower" "$run/roots/upper" "$run/roots/work"
veritysetup open "$dir/source.squashfs" "$mapper" "$dir/source.verity" "$hash"
mount -t squashfs -o ro "/dev/mapper/$mapper" "$lower"
chmod --reference="$lower" "$run/roots/upper"
mount -t overlay overlay -o "lowerdir=$lower,upperdir=$run/roots/upper,workdir=$run/roots/work" "$root"
bash build/apply-live-installer.sh "$root"
if [[ $boot_policy == uefi ]]; then
    rm -- "$root/usr/share/prata/secure-install"
    install -Dm644 /dev/null "$root/usr/share/prata/verity-install"
fi
cmp -- "$root/opt/prataos/payload/target.squashfs" "$run/output/target.squashfs"
mksquashfs "$root" "$tree/squashfs.img" -noappend -comp zstd -processors 4
LIVE
    repack_phase 'nova UKI e ISO Live'
    veritysetup format "$tree/squashfs.img" "$tree/squashfs.verity" > "$dir/verity.txt"
    old_hash=$hash
    hash=$(sed -n 's/^Root hash:[[:space:]]*//p' "$dir/verity.txt")
    [[ $hash =~ ^[0-9a-f]{64}$ ]]
    veritysetup verify "$tree/squashfs.img" "$tree/squashfs.verity" "$hash"
    cmdline=$(tr -d '\000' < "$dir/cmdline")
    cmdline=${cmdline/"prata.verity=$old_hash"/"prata.verity=$hash"}
    [[ $(prata_read_live_parameters <<< "$cmdline") == "PRATA_LIVE $hash" ]]
    stub=$run/inputs/sb-stub.efi
    unsquashfs -cat "$run/output/target.squashfs" usr/share/prata/secure-boot/sb-stub.efi > "$stub"
    build_uki "$stub" "$dir/kernel" "$dir/initrd" "$(<"$run/output/k0.release")" \
        "$cmdline" "$dir/unsigned.efi" "$dir/os-release"
    mv -- "$dir/BOOTX64.EFI" "$dir/original.efi"
    if [[ $uefi_only == uefi ]]; then
        mv -- "$dir/unsigned.efi" "$dir/BOOTX64.EFI"
    else
        sign_efi "$cert" "$key" "$dir/unsigned.efi" "$dir/BOOTX64.EFI"
    fi
    prata_dump_uki_sections "$dir/BOOTX64.EFI" "$dir" \
        ".linux=$dir/new-kernel" ".initrd=$dir/new-initrd" ".osrel=$dir/new-os-release"
    for section in kernel initrd os-release; do cmp "$dir/$section" "$dir/new-$section"; done
    printf 'PrataOS ISO discovery uses the Ventoy EFI parameters.\n' > "$run/media/live/ventoy.dat"
    bash build/pack-secure-iso.sh "$run/media/live" "$label" "$dir/BOOTX64.EFI" "$run/output/prata-personal-live.iso"
    prata_compare_iso_member "$run/output/prata-personal-live.iso" /LiveOS/squashfs.img "$tree/squashfs.img"
    prata_compare_iso_member "$run/output/prata-personal-live.iso" /LiveOS/squashfs.verity "$tree/squashfs.verity"

    repack_phase 'validação estática final'
    bash build/check-personal-media-layout.sh
    repack_phase 'manifesto da candidata'
    (
        cd "$run/output"
        find . -maxdepth 1 -type f -print0 | sort -z | xargs -0 sha256sum > "$run/SHA256SUMS"
        mv -- "$run/SHA256SUMS" SHA256SUMS
        if [[ $qa_only == no ]]; then
            sign_release_manifest
            validate_release_signature
        fi
    )
    if [[ $qa_only == yes ]]; then
        mv -T -- "$run/output" "$run/qa-candidate"
        printf 'REPACK_QA=OK CANDIDATE=%s\n' "$run/qa-candidate"
        return
    fi
    mv -T -- "$run/output" "$run/candidate"
    printf 'REPACK_INSTALADOR=OK CANDIDATE=%s\n' "$run/candidate"
}
