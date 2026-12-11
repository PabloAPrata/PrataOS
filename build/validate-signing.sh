#!/usr/bin/env bash
# Native validation only. Never invokes make or touches firmware.
set +x
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../tests/personal/candidate-common.sh"
[[ $# == 3 && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: validate-signing.sh RUN PRIVATE_ENV BACKUP_ROOT'
check_destination
id=$1
run=$destination/runs/$id
inputs=$run/inputs
[[ -f $run/preflight.ok && $(cat "$run/commit") == "${id%%.*}"* &&
    $(cat "$inputs/secure-boot") == signed ]] || fail 'RUN preparado inválido.'
envfile=$(realpath -e -- "$2")
backup=$(realpath -e -- "$3")
[[ $envfile == /run/prata-signing.*/build.env && -f $envfile &&
    $(stat -c '%u:%a' "$envfile") == 0:600 &&
    $(stat -c '%u:%a' "${envfile%/*}") == 0:700 &&
    $(findmnt -T "$envfile" -nro FSTYPE) == tmpfs ]] || fail 'Ambiente privado fora do tmpfs protegido.'
[[ -d $backup && ${backup##*/} == prata-signing-backup.* && $(stat -c '%u:%a' "$backup") == 0:700 &&
    $backup != "$destination" && $backup != "$destination/"* &&
    $backup != "$(realpath -e -- "$ops/../..")/"* ]] || fail 'Destino de backup inválido.'
for file in signing-keys.tar.gpg SHA256SUMS; do
    [[ -f $backup/$file && ! -L $backup/$file && $(stat -c '%u:%a' "$backup/$file") == 0:600 ]] ||
        fail 'Backup cifrado ou manifesto com permissões inesperadas.'
done
# The trusted preparer created this root-only file. Do not print its contents.
source "$envfile"
if [[ -t 0 ]]; then export GPG_TTY=$(tty); fi
[[ -d $RELEASE_GNUPGHOME && $(stat -c '%u:%a' "$RELEASE_GNUPGHOME") == 0:700 ]]
[[ $SB_EFI_KEY == "${envfile%/*}/efi.key" && $SB_EFI_CERT == "${envfile%/*}/efi.pem" &&
    $SB_MODULE_KEY == "${envfile%/*}/module.key" && $SB_MODULE_CERT == "${envfile%/*}/module.pem" ]]
for file in "$SB_EFI_KEY" "$SB_EFI_CERT" "$SB_MODULE_KEY" "$SB_MODULE_CERT"; do
    [[ -f $file && ! -L $file && $(stat -c '%u:%a' "$file") == 0:600 ]]
done

scratch=$(mktemp -d /run/prata-signing-check.XXXXXXXX)
cleanup() {
    rm -f -- "$scratch"/{efi.pub,module.pub,qa.efi,receipt,receipt.sig,cert.pub}
    rmdir -- "$scratch"
}
trap cleanup EXIT
for role in efi module; do
    case "$role" in
        efi) cert=$SB_EFI_CERT key=$SB_EFI_KEY ;;
        module) cert=$SB_MODULE_CERT key=$SB_MODULE_KEY ;;
    esac
    openssl x509 -in "$cert" -checkend 86400 -noout
    openssl pkey -in "$key" -passin pass: -pubout > "$scratch/$role.pub"
    openssl x509 -in "$cert" -pubkey -noout > "$scratch/cert.pub"
    cmp -s "$scratch/$role.pub" "$scratch/cert.pub" || fail "Chave e certificado divergem: $role"
    cmp -s "$cert" "$inputs/sb-$role.pem" || fail "Certificado diverge do preflight: $role"
    printf '%s: permissão, par e certificado fixado OK\n' "$role"
done
if cmp -s "$scratch/efi.pub" "$scratch/module.pub"; then fail 'As duas identidades usam a mesma chave.'; fi

for tool in ukify sbsign sbverify; do command -v "$tool" >/dev/null; done
cmp -s "$SB_REFIND" "$inputs/sb-refind.efi"
cmp -s "$SB_STUB" "$inputs/sb-stub.efi"
ukify inspect "$SB_STUB" >/dev/null
sbsign --key "$SB_EFI_KEY" --cert "$SB_EFI_CERT" --output "$scratch/qa.efi" "$SB_REFIND"
sbverify --cert "$SB_EFI_CERT" "$scratch/qa.efi"

(
    cd "$backup"
    awk '$2=="signing-keys.tar.gpg" {print; n++} END {exit n!=1}' SHA256SUMS | sha256sum --strict -c -
)
# Stream the decrypted tar into a checker. Do not extract it or print key bytes.
gpg --homedir "$RELEASE_GNUPGHOME" --decrypt "$backup/signing-keys.tar.gpg" |
    python3 -c '
from pathlib import Path
import hmac
import sys
import tarfile

base = Path(sys.argv[1])
expected = {"efi.key", "efi.pem", "module.key", "module.pem"}
seen = set()
with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as archive:
    for member in archive:
        name = member.name
        if name not in expected or name in seen or not member.isfile() or member.size > 16384:
            raise SystemExit("Conteúdo inesperado no backup cifrado.")
        if not hmac.compare_digest(archive.extractfile(member).read(), (base / name).read_bytes()):
            raise SystemExit("Backup diverge do ambiente privado.")
        seen.add(name)
# Drain tar padding so GnuPG can verify and return its real exit status.
while sys.stdin.buffer.read(65536):
    pass
if seen != expected:
    raise SystemExit("Backup cifrado incompleto.")
' "${envfile%/*}"
printf 'Backup cifrado: checksum, descriptografia e quatro arquivos correspondentes OK\n'

key=$(cat "$inputs/release-key")
[[ $key =~ ^[[:xdigit:]]{40}$ ]]
printf 'PrataOS signing check %s\n' "$id" > "$scratch/receipt"
gpg --batch --homedir "$RELEASE_GNUPGHOME" --local-user "$key" --detach-sign \
    --output "$scratch/receipt.sig" "$scratch/receipt"
gpgv --status-fd 1 --keyring "$inputs/release.gpg" "$scratch/receipt.sig" "$scratch/receipt" |
    awk -v key="${key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
printf 'VALIDACAO_ASSINATURA=OK RUN=%s\n' "$id"
