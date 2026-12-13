#!/usr/bin/env bash
# Verify the actual release candidate and create disposable OVMF variable stores.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/candidate-common.sh"
[[ ( $# == 1 || $# == 2 ) && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] || fail 'Uso: prepare-candidate-qa.sh RUN [CANDIDATE]'
check_destination
id=$1
candidate=$(qa_candidate "$id" "${2:-}")
inputs=$destination/runs/$id/inputs
recovered=no
if qa_recovered_candidate "$id" "$candidate"; then
    recovered=yes
    key=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
    ring=$candidate/release.gpg
    cert=$candidate/secure-boot-db.pem
else
    [[ -f $destination/runs/$id/test.ok && $(cat "$inputs/secure-boot") == signed ]]
    key=$(cat "$inputs/release-key")
    ring=$inputs/release.gpg
    cert=$inputs/sb-efi.pem
fi
project=$(realpath -e -- "$ops/../..")
code=$(realpath -e -- "${OVMF_CODE:-/usr/share/edk2/OvmfX64/OVMF_CODE.secboot.fd}")
vars=$(realpath -e -- "${OVMF_VARS:-/usr/share/edk2/OvmfX64/OVMF_VARS.fd}")
[[ -f $code && -f $vars ]]
qa=$(mktemp -d "$destination/secure-boot-qa.XXXXXXXX")
printf 'QA_ROOT=%s\n' "$qa"
{
    cd "$candidate"
    gpgv --status-fd 1 --keyring "$ring" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
    find . -maxdepth 1 -type f -name 'prata-personal-*.iso' -print
    awk '$2 ~ /^\.\/prata-personal-(live|recovery)\.iso$/ {++n[$2]; ++total}
         END {exit length(n)!=2 || total!=2}' SHA256SUMS
    sha256sum --strict -c SHA256SUMS
    if [[ $recovered == yes ]]; then
        for file in release.gpg secure-boot-db.pem k0.release k3.release proveniencia.txt target.squashfs; do
            [[ -f $file && ! -L $file ]]
            awk -v file="./$file" '$2==file {++n} END{exit n!=1}' SHA256SUMS
        done
    fi
    sha256sum SHA256SUMS
} 2>&1 | tee "$qa/candidate-verification.log"
printf '%s\n' "$id" > "$qa/run"
printf '%s\n' "$candidate" > "$qa/candidate"
sha256sum -- "$candidate/SHA256SUMS" "$code" "$vars" \
    > "$qa/inputs.sha256"
[[ $(findmnt -T /run -nro FSTYPE) == tmpfs ]] || fail '/run deve ser tmpfs.'
temporary=$(mktemp -d /run/prata-qa-cert.XXXXXXXX)
trap 'rm -f -- "$temporary/platform.key" "$temporary/revoked.key"; rmdir -- "$temporary"' EXIT
for purpose in platform revoked; do
    openssl req -x509 -newkey rsa:2048 -nodes -days 7 -outform DER \
        -subj "/CN=PrataOS OVMF QA $purpose" -keyout "$temporary/$purpose.key" \
        -out "$qa/$purpose.cer" 2> "$qa/openssl-$purpose.log"
done
openssl x509 -in "$cert" -outform DER -out "$qa/prata.cer"
python3 "$project/tests/personal/ovmf-vars.py" "$vars" "$qa/trusted-vars.fd" \
    "$qa/platform.cer" "$qa/prata.cer" "$qa/revoked.cer"
# A valid signature from the candidate's own certificate must fail on this copy.
python3 "$project/tests/personal/ovmf-vars.py" "$vars" "$qa/revoked-vars.fd" \
    "$qa/platform.cer" "$qa/revoked.cer" "$qa/prata.cer"
printf '\nExecute Live e Recovery com cópias de trusted-vars.fd. Use revoked-vars.fd para o caso negativo.\n'
printf 'As variáveis são arquivos locais de QA. Nenhuma NVRAM física foi alterada.\n'
