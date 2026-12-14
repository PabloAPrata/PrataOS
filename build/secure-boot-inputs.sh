#!/usr/bin/env bash
set -euo pipefail
source boot/secure-boot.sh
inputs=${run:?}/inputs
mode=${SECURE_BOOT:-signed}
case "$mode" in
    off) echo off > "$inputs/secure-boot"; exit ;;
    signed|uefi) printf '%s\n' "$mode" > "$inputs/secure-boot" ;;
    *) die "SECURE_BOOT deve ser off, uefi ou signed." ;;
esac
tools=(ukify openssl xorriso mkfs.vfat mcopy mmd veritysetup objdump)
types=(MODULE)
if [[ $mode == signed ]]; then
    tools+=(sbsign sbverify)
    types=(EFI MODULE)
fi
for tool in "${tools[@]}"; do
    command -v "$tool" >/dev/null || die "Ferramenta ausente: $tool"
done
for type in "${types[@]}"; do
    cert_var=SB_${type}_CERT
    key_var=SB_${type}_KEY
    cert="$inputs/sb-${type,,}.pem"
    openssl x509 -in "${!cert_var:?Certificado PEM obrigatório}" -out "$cert"
    key=$(private_key "${!key_var:?Chave PEM obrigatória}" "$base")
    [[ $key != "$project/"* ]] || die "Chave dentro do checkout."
    key_pub=$(openssl pkey -in "$key" -passin pass: -pubout)
    cert_pub=$(openssl x509 -in "$cert" -pubkey -noout)
    [[ -n $key_pub && $key_pub == "$cert_pub" ]] || die "Chave e certificado não correspondem: $type"
done
if [[ $mode == signed ]] && cmp -s <(openssl x509 -in "$inputs/sb-efi.pem" -pubkey -noout) \
    <(openssl x509 -in "$inputs/sb-module.pem" -pubkey -noout); then
    die "Use chaves diferentes para EFI e módulos."
fi
if [[ $mode == uefi ]]; then
    SB_STUB=${SB_STUB:-/usr/lib/systemd/boot/efi/linuxx64.efi.stub}
    SB_REFIND=${SB_REFIND:-/usr/lib64/refind/refind/refind_x64.efi}
fi
install -m644 "${SB_STUB:?Informe o systemd-stub x64 autenticado}" "$inputs/sb-stub.efi"
install -m644 "${SB_REFIND:?Informe o rEFInd x64 autenticado}" "$inputs/sb-refind.efi"
for image in "$inputs"/sb-{stub,refind}.efi; do
    objdump -p "$image" | grep -E '^[[:space:]]*Subsystem[[:space:]]+0*0a[[:space:]]+\(EFI application\)' >/dev/null ||
        die "Entrada inválida para aplicação EFI: $image"
done
