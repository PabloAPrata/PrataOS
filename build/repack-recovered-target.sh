#!/usr/bin/env bash
# Helpers for the specifically audited historical candidate without a RUN directory.

prata_recovered_inputs() (
    [[ $1 == fc47a513f623.RIUBwCTb ]] || fail 'O RUN não tem uma referência de recuperação auditada.'
    directory=$2
    for file in prata-personal-live.iso prata-personal-recovery.iso original-efi.pem release.gpg; do
        [[ -s $directory/$file && -f $directory/$file && ! -L $directory/$file ]] ||
            fail "Insumo de recuperação ausente ou indireto: $file"
    done
    (
        cd -- "$directory"
        sha256sum --strict -c "$project/manifests/$1-recovery.sha256"
    ) || fail 'As ISOs de origem divergem da referência auditada.'
    fingerprint=$(openssl x509 -in "$directory/original-efi.pem" -outform DER | sha256sum)
    [[ ${fingerprint%% *} == 47dc758ea0091ce7ebdd02d4f5dcf48bad40c9321344bf7532824bab73da039d ]] ||
        fail 'Certificado EFI de origem diferente da referência auditada.'
    public_home=$(mktemp -d)
    trap 'rm -f -- "$public_home"/{trustdb.gpg,pubring.kbx,pubring.gpg}; rmdir -- "$public_home"' EXIT
    primary=$(gpg --no-options --batch --no-autostart --homedir "$public_home" --with-colons --show-keys "$directory/release.gpg" |
        awk -F: '$1=="pub" {primary=1; ++n} $1=="fpr" && primary {print $10; primary=0} END{exit n!=1}')
    [[ $primary == B1255EF273E6A0F233F08B7EC0030E9C3EC07340 ]] ||
        fail 'Chave GPG de origem diferente da referência auditada.'
)

prata_replace_efi_signature() (
    local original=$1 cert=$2 key=$3 output=$4 temporary entry n
    temporary=$(mktemp "${output%/*}/.prata-resign.XXXXXXXX")
    trap 'rm -f -- "$temporary"' EXIT
    cp -- "$original" "$temporary"
    # sbattach removes one certificate-table entry at a time. Read its actual
    # PE directory after each removal rather than trusting a diagnostic string.
    for n in {0..8}; do
        entry=$(objdump -p -- "$temporary" | awk '$1=="Entry" && $2==4 && /Security Directory/ {print $3, $4; ++n} END{exit n!=1}') || return
        if [[ $entry =~ ^0+[[:space:]]0+$ ]]; then
            sign_efi "$cert" "$key" "$temporary" "$output"
            return
        fi
        ((n < 8)) || break
        sbattach --remove "$temporary" || return
    done
    fail 'Tabela de assinaturas EFI inesperada.'
)

prata_repack_recovered_target() {
    local payload=$1 original_cert=$2 k0=$3 k3=$4 root=$run/roots/recovered-target
    local bootdir="$root/usr/share/prata/secure-boot" image hash name receipt work section
    local -a before after
    local cert=$run/inputs/sb-efi.pem
    hash=$(sha256sum -- "$payload/target.squashfs")
    [[ ${hash%% *} == 6f30c0d4ac2c0076d3a7557c28bd47313bccd9dc97eda019ec020a10e2149605 ]] ||
        fail 'O Target assinado não corresponde à instância histórica auditada.'
    unsquashfs -processors 4 -d "$root" "$payload/target.squashfs"
    [[ $(<"$root/usr/share/prata/k0.release") == "$k0" &&
        $(<"$root/usr/share/prata/k3.release") == "$k3" ]]
    openssl x509 -in "$bootdir/sb-efi.pem" -outform DER | cmp - <(openssl x509 -in "$original_cert" -outform DER)
    hash=$(openssl x509 -in "$bootdir/sb-module.pem" -outform DER | sha256sum)
    [[ ${hash%% *} == afccc828e572c2f8fffb5dbeb403df855a00fd87e66b95ae25b71313c27ff672 ]]
    printf '%s  %s\n' e00b4d1505b58ba443016894acfbe55ce83797e0a65172ba7bd2d731bbf4ffc7 "$root/boot/config-$k3" |
        sha256sum --strict -c -
    for name in refind k0 k3; do verify_efi "$original_cert" "$bootdir/$name.efi"; done
    python3 boot/module-sign.py "$root/usr/lib/modules/$k3/updates/nvidia" "$bootdir/sb-module.pem"
    receipt="$run/output/kernels-preservados.sha256"
    (cd "$root"; find boot usr/lib/modules -type f -print0 | sort -z | xargs -0 sha256sum) > "$receipt"
    install -m644 "$bootdir/sb-stub.efi" "$run/inputs/sb-stub.efi"
    for name in configure-boot configure-gnome-keyboard; do
        install -m755 "installer/$name.sh" "$root/usr/libexec/prata-$name"
    done
    if ! cmp -s <(openssl x509 -in "$cert" -outform DER) <(openssl x509 -in "$original_cert" -outform DER); then
        for name in refind k0 k3; do
            if [[ $name == refind ]]; then
                prata_replace_efi_signature "$bootdir/$name.efi" "$cert" "$key" "$bootdir/$name.efi"
                continue
            fi
            work="$run/media/recovered-$name"
            mkdir "$work"
            before=()
            after=()
            for section in linux initrd cmdline osrel uname; do
                before+=(".$section=$work/original-$section")
                after+=(".$section=$work/resigned-$section")
            done
            prata_dump_uki_sections "$bootdir/$name.efi" "$work" "${before[@]}"
            prata_replace_efi_signature "$bootdir/$name.efi" "$cert" "$key" "$bootdir/$name.efi"
            prata_dump_uki_sections "$bootdir/$name.efi" "$work" "${after[@]}"
            for section in linux initrd cmdline osrel uname; do
                cmp -- "$work/original-$section" "$work/resigned-$section"
            done
        done
        install -m644 "$cert" "$bootdir/sb-efi.pem"
    fi
    image=$run/output/target.squashfs
    mksquashfs "$root" "$image" -noappend -comp zstd -processors 4
    unsquashfs -processors 4 -d "$run/roots/recovered-proof" "$image" boot usr/lib/modules
    (cd "$run/roots/recovered-proof"; sha256sum --strict --quiet -c "$receipt")
    diff -qr --no-dereference -- "$root/boot" "$run/roots/recovered-proof/boot"
    diff -qr --no-dereference -- "$root/usr/lib/modules" "$run/roots/recovered-proof/usr/lib/modules"
    install -m644 "$image" "$payload/target.squashfs.new"
    mv -fT -- "$payload/target.squashfs.new" "$payload/target.squashfs"
    (
        cd "$payload"
        sha256sum -- target.squashfs > SHA256SUMS
        rm -- SHA256SUMS.sig
        sign_release_manifest
        validate_release_signature
    )
}
