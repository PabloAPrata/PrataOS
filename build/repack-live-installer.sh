#!/usr/bin/env bash
# Reuse the authenticated Stage4 and signed K0 from the source candidate.
set +x
set -Eeuo pipefail
phase=preflight
trap 'printf "REPACK_FALHA fase=%s linha=%s status=%s\n" "$phase" "$LINENO" "$?" >&2' ERR
repack_phase() {
    phase=$1
    printf "REPACK_FASE=%s\n" "$phase"
}
source "$(dirname -- "${BASH_SOURCE[0]}")/../tests/personal/candidate-common.sh"
[[ ( $# == 2 || $# == 3 ) && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: repack-live-installer.sh RUN PRIVATE_ENV [REPACK_ROOT_ANTERIOR]'
check_destination
project=$(realpath -e -- "$ops/../..")
export project
cd "$project"
source boot/secure-boot.sh
source build/uki-sections.sh
source config/dracut/95prata-verity/prata-live-root.sh
source build/repack-installer-source.sh
source build/repack-recovered-target.sh
source build/repack-signed-live-config.sh

id=$1
original=$destination/runs/$id
candidate=$destination/candidates/$id
source_inputs=$original/inputs
recovered=${PRATA_RECOVERED_ISOS:-}
signed_source=${PRATA_SIGNED_LIVE_CONFIG_SOURCE:-}
uefi_only=${PRATA_REPACK_EFI:-signed}
qa_only=no
case "$uefi_only" in signed|uefi) ;; *) fail 'PRATA_REPACK_EFI deve ser uefi ou signed.' ;; esac
if [[ $2 == --qa ]]; then
    [[ $uefi_only == uefi ]] || fail 'Use --qa com PRATA_REPACK_EFI=uefi.'
    qa_only=yes
else
    envfile=$(realpath -e -- "$2")
    [[ $envfile == /run/prata-signing.*/build.env && $(stat -c '%u:%a' "$envfile") == 0:600 &&
        $(stat -c '%u:%a' "${envfile%/*}") == 0:700 &&
        $(findmnt -T "$envfile" -nro FSTYPE) == tmpfs ]] || fail 'Use o PRIVATE_ENV root:0600 em tmpfs.'
    source "$envfile"
fi
git_check=(git -c "safe.directory=$project")
commit=$("${git_check[@]}" rev-parse HEAD)
[[ -z $("${git_check[@]}" status --porcelain --untracked-files=normal) ]] ||
    fail 'Use um checkout limpo da revisão do instalador.'
for tool in xorriso mcopy mkfs.vfat ukify sbverify gpg gpgv objcopy openssl lsinitrd \
    veritysetup blkid unsquashfs mksquashfs; do
    command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
done
prata_check_squashfs_zstd || fail 'Use mksquashfs e unsquashfs com suporte funcional a zstd.'
if [[ $uefi_only == uefi ]]; then
    [[ $# == 2 && -n $recovered && -n $signed_source ]] ||
        fail 'A rota UEFI requer a candidata assinada e o keyring público de referência.'
    source_inputs=$(realpath -e -- "$recovered")
    cert=$signed_source/secure-boot-db.pem
    release_key=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
elif [[ -n $recovered ]]; then
    [[ $# == 2 ]] || fail 'A recuperação por ISO exige uma tentativa nova.'
    candidate=$(realpath -e -- "$recovered")
    prata_recovered_inputs "$id" "$candidate"
    source_inputs=$candidate
    original_cert=$candidate/original-efi.pem
    cert=${SB_EFI_CERT:-$original_cert}
    if ! cmp -s <(openssl x509 -in "$cert" -outform DER) <(openssl x509 -in "$original_cert" -outform DER); then
        command -v sbattach >/dev/null && command -v objdump >/dev/null || fail 'Disponibilize sbattach e objdump para a rotação EFI.'
    fi
    release_key=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
else
    [[ -f $original/test.ok && $(cat "$source_inputs/secure-boot") == signed ]]
    original_cert=$source_inputs/sb-efi.pem
    cert=$original_cert
    release_key=$(cat "$source_inputs/release-key")
fi
if [[ $uefi_only == signed ]]; then
    command -v sbsign >/dev/null || fail 'Ferramenta ausente: sbsign'
    key=$(private_key "${SB_EFI_KEY:?Informe a chave EFI autorizada}" "$destination")
    [[ $key == "${envfile%/*}/efi.key" ]]
    key_public=$(openssl pkey -in "$key" -passin pass: -pubout)
    [[ -n $key_public && $key_public == "$(openssl x509 -in "$cert" -pubkey -noout)" ]]
fi
[[ $release_key =~ ^[[:xdigit:]]{40}$ ]]
if [[ $qa_only == no ]]; then
    release_home=$(realpath -e -- "${RELEASE_GNUPGHOME:?Informe o GNUPGHOME da release}")
    [[ $(stat -c '%u:%a' "$release_home") == 0:700 &&
        $release_home != "$destination/"* && $release_home != "$project/"* ]]
fi
if [[ $qa_only == no && -t 0 ]] && GPG_TTY=$(tty 2>/dev/null); then
    export GPG_TTY
fi
sign_release_manifest() {
    local -a mode=(--batch)
    if [[ -t 0 && -n ${GPG_TTY:-} ]]; then
        printf 'REPACK_FASE=Pinentry do manifesto final\n'
        gpg-connect-agent --homedir "$release_home" UPDATESTARTUPTTY /bye >/dev/null
        mode=(--pinentry-mode default)
    fi
    gpg "${mode[@]}" --homedir "$release_home" --local-user "$release_key" --detach-sign SHA256SUMS
}
validate_release_signature() {
    gpgv --status-fd 1 --keyring "${1:-$run/inputs/release.gpg}" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${release_key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
}
if [[ -n $signed_source ]]; then
    [[ -n $recovered && -z ${PRATA_INSTALLER_LIVE_SEED:-} ]] ||
        fail 'A atualização de configuração usa uma candidata recuperada assinada e seu Calamares já instalado.'
    prata_repack_signed_live_config "$signed_source"
    exit
fi
if [[ -z $recovered ]]; then
    (
        cd "$candidate"
        validate_release_signature "$source_inputs/release.gpg"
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
fi
previous=''
if [[ $# == 3 ]]; then
    previous=$(realpath -e -- "$3")
    [[ $previous =~ ^"$destination"/prata-installer-repack\.[[:alnum:]]{8}$ &&
        $(stat -c '%u:%a' "$previous") == 0:700 &&
        -f $previous/output/proveniencia.txt && ! -L $previous/output &&
        ! -L $previous/media && ! -e $previous/candidate ]] ||
        fail 'Informe uma tentativa incompleta na área privada do reempacotamento.'
    source_manifest=$(sha256sum -- "$candidate/SHA256SUMS")
    grep -Fxq "source_run=$id" "$previous/output/proveniencia.txt" &&
        grep -Fxq "$source_manifest" "$previous/output/proveniencia.txt" ||
        fail 'A tentativa anterior não corresponde ao manifesto autenticado da candidata-base.'
fi
required=$(du -cb -- "$candidate/"prata-personal-{live,recovery}.iso | awk 'END {print $1}')
free=$(df -B1 --output=avail "$destination" | tail -n 1)
((free >= required * 4 + 8 * 1024**3)) || fail 'Espaço insuficiente para extrair e reempacotar as mídias.'

run=$(mktemp -d "$destination/prata-installer-repack.XXXXXXXX")
export run
export SB_EFI_KEY="$key"
mkdir -p "$run"/{roots,kernel,logs,media,inputs,output}
printf 'REPACK_ROOT=%s\n' "$run"
exec > >(tee -a "$run/repack.log") 2>&1
repack_phase 'cópia dos insumos autenticados'
if [[ -n $recovered ]]; then
    printf 'signed\n' > "$run/inputs/secure-boot"
    cp -- "$source_inputs/release.gpg" "$run/inputs/"
    openssl x509 -in "$cert" -out "$run/inputs/sb-efi.pem"
    printf '%s\n' 6.18.65-gentoo-dist-bin > "$run/kernel/k0.release"
    printf '%s\n' 7.3.7-gentoo-prata-k3-baseline-fc47a513f623-RIUBwCTb > "$run/kernel/k3.release"
    cp -- "$run/inputs/release.gpg" "$run/kernel/"{k0,k3}.release "$run/output/"
    {
        printf 'source_run=%s\nmedia_commit=%s\nsource_type=authenticated-iso\n' "$id" "$commit"
        cat "$project/manifests/$id-recovery.sha256"
    } > "$run/output/proveniencia.txt"
else
    for file in secure-boot release.gpg sb-efi.pem sb-stub.efi; do
        cp -- "$source_inputs/$file" "$run/inputs/"
    done
    cp -- "$original/kernel/"{k0,k3}.release "$run/kernel/"
    cp --reflink=auto -- "$candidate/target.squashfs" "$run/output/"
    {
        printf 'source_run=%s\nsource_commit=%s\nmedia_commit=%s\n' "$id" "$(cat "$original/commit")" "$commit"
        sha256sum -- "$candidate/SHA256SUMS"
        if [[ -n $previous ]]; then printf 'previous_attempt=%s\n' "${previous##*/}"; fi
    } > "$run/output/proveniencia.txt"
fi
printf '%s\n' "$release_key" > "$run/inputs/release-key"
cp -- "$run/inputs/sb-efi.pem" "$run/output/secure-boot-db.pem"

if [[ -z ${PRATA_INSTALLER_LIVE_SEED:-} && -n $previous &&
    -d $previous/roots/live && ! -L $previous/roots && ! -L $previous/roots/live ]]; then
    if command -v rsync >/dev/null; then
        reuse_live="$previous/roots/live"
    else
        printf 'RAIZ_LIVE_REUTILIZACAO=indisponível (rsync ausente)\n'
        reuse_live=''
    fi
else
    reuse_live=''
fi

for edition in live recovery; do
    stage=$run/media/source-$edition
    root=$run/roots/$edition
    label=PRATA_${edition^^}
    mkdir "$stage"
    source_iso=$candidate/prata-personal-$edition.iso
    repack_phase "$edition: extração da ISO"
    prior_stage=$previous/media/source-$edition
    if [[ $edition == live && -n $reuse_live ]]; then
        if [[ -d $prior_stage && ! -L $prior_stage && -f $prior_stage/esp && ! -L $prior_stage/esp ]]; then
            prata_reuse_iso_esp "$source_iso" "$prior_stage" "$stage" ||
                fail 'Live: a ESP anterior diverge da ISO autenticada.'
        else
            xorriso -osirrox on -indev "$source_iso" -extract /boot/efi.img "$stage/esp"
        fi
    elif [[ -n $previous && -d $prior_stage && ! -L $prior_stage &&
            -s $prior_stage/esp && -s $prior_stage/squashfs && -s $prior_stage/verity ]]; then
        repack_phase "$edition: comparação da extração anterior com a ISO autenticada"
        prata_reuse_iso_extraction "$source_iso" "$prior_stage" "$stage" ||
            fail "$edition: extração anterior incompleta ou divergente."
        printf 'EXTRACAO_REUTILIZADA=%s\n' "$edition"
    else
        xorriso -osirrox on -indev "$source_iso" \
            -extract /boot/efi.img "$stage/esp" -extract /LiveOS/squashfs.img "$stage/squashfs" \
            -extract /LiveOS/squashfs.verity "$stage/verity"
    fi
    repack_phase "$edition: verificação EFI da UKI de origem"
    mcopy -i "$stage/esp" ::/EFI/BOOT/BOOTX64.EFI "$stage/uki"
    verify_efi "$original_cert" "$stage/uki"
    repack_phase "$edition: extração das seções PE"
    prata_dump_uki_sections "$stage/uki" "$stage" \
        ".linux=$stage/kernel" ".cmdline=$stage/cmdline" ".osrel=$stage/os-release"
    repack_phase "$edition: leitura da .cmdline autenticada"
    params=$(prata_read_uki_live_parameters "$stage/cmdline") ||
        fail "$edition: .cmdline inválida ou sem root/prata.verity válidos."
    read -r found_label hash <<< "$params"
    [[ $found_label == "$label" ]] || fail "$edition: rótulo assinado não corresponde à edição."
    root_reused=no
    if [[ $edition == live && -n $reuse_live ]]; then
        repack_phase 'live: validação integral da raiz anterior'
        cp -a --reflink=auto --one-file-system -- "$reuse_live" "$root"
        validation=0
        unshare --mount --propagation private bash build/repack-verify-live-root.sh \
            "$source_iso" "$hash" "$root" || validation=$?
        case "$validation" in
            0) root_reused=yes; printf 'RAIZ_LIVE_REUTILIZADA=OK\n' ;;
            42)
                mv -T -- "$root" "$run/roots/.live-rejeitada"
                printf 'RAIZ_LIVE_REUTILIZADA=RECUSADA; extraindo novamente da ISO autenticada.\n'
                xorriso -osirrox on -indev "$source_iso" \
                    -extract /LiveOS/squashfs.img "$stage/squashfs" \
                    -extract /LiveOS/squashfs.verity "$stage/verity"
                ;;
            *) fail 'Falha ao validar a raiz Live; confira o log. Retome pela extração autenticada se a comparação estiver indisponível.' ;;
        esac
    fi
    if [[ $root_reused == no ]]; then
        repack_phase "$edition: autenticação dm-verity e extração do SquashFS"
        veritysetup verify "$stage/squashfs" "$stage/verity" "$hash"
        unsquashfs -processors 4 -d "$root" "$stage/squashfs"
    fi
    cmp "$stage/kernel" "$root/boot/vmlinuz-$(cat "$run/kernel/k0.release")"
    repack_phase "$edition: verificação do payload e configuração"
    if [[ $edition == live ]]; then
        payload=$root/opt/prataos/payload
        bash installer/verify-payload.sh "$payload" "$run/inputs/release.gpg"
        if [[ -n $recovered ]]; then
            repack_phase 'live: atualização dos hooks do Target autenticado'
            prata_repack_recovered_target "$payload" "$original_cert" \
                "$(cat "$run/kernel/k0.release")" "$(cat "$run/kernel/k3.release")"
        fi
        cmp "$payload/target.squashfs" "$run/output/target.squashfs"
        if [[ $root_reused == no ]]; then
            if [[ ! -f $root/var/db/pkg/app-admin/calamares-3.4.2-r2/SLOT ]]; then
                bash build/repack-install-live-packages.sh
            fi
            if [[ -n $recovered && -n ${PRATA_RECOVERED_UNSQUASHFS:-} ]]; then
                prata_install_recovered_unsquashfs "$PRATA_RECOVERED_UNSQUASHFS" "$root" ||
                    fail 'O unsquashfs de recuperação diverge do binário autenticado.'
            fi
            bash build/apply-live-installer.sh "$root"
        fi
    else
        printf 'prataos-recovery\n' > "$root/etc/hostname"
    fi
    if [[ $root_reused == no ]]; then rm -- "$stage/squashfs" "$stage/verity"; fi
    repack_phase "$edition: geração da mídia assinada"
    bash build/secure-boot-media.sh "$edition" "$stage/os-release"
    repack_phase "$edition: releitura e comparação dos artefatos"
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
repack_phase 'assinatura e validação do manifesto'
(
    cd "$run/output"
    find . -maxdepth 1 -type f -print0 | sort -z | xargs -0 sha256sum > "$run/SHA256SUMS"
    mv -- "$run/SHA256SUMS" SHA256SUMS
    sign_release_manifest
    validate_release_signature
    sha256sum --strict -c SHA256SUMS
)
repack_phase 'validação estática final'
bash build/check-personal-media.sh
mv -T -- "$run/output" "$run/candidate"
printf 'REPACK_INSTALADOR=OK CANDIDATE=%s\n' "$run/candidate"
