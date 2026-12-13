#!/usr/bin/env bash
set -euo pipefail
source boot/secure-boot.sh
inputs=${run:?}/inputs
case "${SECURE_BOOT:-signed}" in
    off) echo off > "$inputs/secure-boot"; exit ;;
    signed) echo signed > "$inputs/secure-boot" ;;
    *) die "SECURE_BOOT deve ser off ou signed." ;;
esac
for tool in ukify sbsign sbverify openssl xorriso mkfs.vfat mcopy mmd veritysetup objdump; do
    command -v "$tool" >/dev/null || die "Ferramenta ausente: $tool"
done
for type in EFI MODULE; do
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
if cmp -s <(openssl x509 -in "$inputs/sb-efi.pem" -pubkey -noout) \
    <(openssl x509 -in "$inputs/sb-module.pem" -pubkey -noout); then
    die "Use chaves diferentes para EFI e módulos."
fi
install -m644 "${SB_STUB:?Informe o systemd-stub x64 autenticado}" "$inputs/sb-stub.efi"
install -m644 "${SB_REFIND:?Informe o rEFInd x64 autenticado}" "$inputs/sb-refind.efi"
for image in "$inputs"/sb-{stub,refind}.efi; do
    objdump -p "$image" | grep -E '^[[:space:]]*Subsystem[[:space:]]+0*0a[[:space:]]+\(EFI application\)' >/dev/null ||
        die "Entrada inválida para aplicação EFI: $image"
done
