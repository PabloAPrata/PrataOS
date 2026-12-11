#!/usr/bin/env bash
# Native, offline repack and preparation of disposable OVMF tests.
set +x
set -Eeuo pipefail
phase=preflight
trap 'printf "NATIVE_QA_FALHA fase=%s linha=%s status=%s\n" "$phase" "$LINENO" "$?" >&2' ERR
source "$(dirname -- "${BASH_SOURCE[0]}")/candidate-common.sh"
[[ ( $# == 3 || $# == 4 ) && -t 0 ]] ||
    fail 'Uso: native-installer-qa.sh RUN BACKUP_ROOT RELEASE_GNUPGHOME [TOOLS_ROOT]'
check_destination
[[ ,$(findmnt -T "$destination" -nro OPTIONS), == *,rw,* ]] || fail 'BUILD_ROOT está somente leitura.'
project=$(realpath -e -- "$ops/../..")
cd "$project"
git_check=(git -c "safe.directory=$project")
"${git_check[@]}" merge-base --is-ancestor 6a014ee HEAD ||
    fail 'Use a revisão 6a014ee ou um descendente na branch do instalador.'
[[ -z $("${git_check[@]}" status --porcelain --untracked-files=normal) ]] ||
    fail 'Use o checkout limpo.'
"${git_check[@]}" diff --quiet 6a014ee HEAD -- boot build config installer \
    ':(exclude)build/repack-live-installer.sh' ':(exclude)build/repack-installer-source.sh' \
    ':(exclude)build/repack-verify-live-root.sh' ':(exclude)build/secure-boot-media.sh' \
    ':(exclude)build/personal-dracut.sh' ':(exclude)build/repack-compare-live-files.py' ||
    fail 'A receita em HEAD diverge de 6a014ee; revise a proveniência antes do reempacotamento.'
[[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]] || fail 'KVM indisponível.'
swap=$(swapon --show=SIZE --bytes --noheadings | awk '{sum += $1} END {printf "%.0f", sum}')
# A swap de 32 GiB pode descontar o cabeçalho e o alinhamento do dispositivo.
((swap >= 32 * 1024**3 - 16 * 1024**2)) || fail 'A swap de 32 GiB precisa estar ativa.'
for tool in qemu-system-x86_64 qemu-img xorriso mcopy mmd mkfs.vfat veritysetup \
    python3 mksquashfs unsquashfs openssl sfdisk blkid gpg gpgv; do
    command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
done
[[ -f ${OVMF_CODE:-/usr/share/edk2/OvmfX64/OVMF_CODE.secboot.fd} &&
    -f ${OVMF_VARS:-/usr/share/edk2/OvmfX64/OVMF_VARS.fd} ]] ||
    fail 'Indique OVMF_CODE e OVMF_VARS para firmware Secure Boot e variáveis compatíveis.'
qa_sbverify "${4:-}" >/dev/null

session=$(mktemp -d "$destination/prata-native-qa.XXXXXXXX")
printf 'NATIVE_QA=%s\n' "$session"
exec > >(tee -a "$session/session.log") 2>&1
secret_dir=''
cleanup() {
    if [[ -z $secret_dir ]]; then return 0; fi
    if [[ $secret_dir =~ ^/run/prata-signing\.[[:alnum:]]{8}$ && ! -L $secret_dir &&
          $(stat -c '%u:%a' "$secret_dir") == 0:700 &&
          $(findmnt -T "$secret_dir" -nro FSTYPE) == tmpfs ]] &&
        rm -f -- "$secret_dir"/{efi.key,efi.pem,module.key,module.pem,build.env} &&
        rmdir -- "$secret_dir" && [[ ! -e $secret_dir && ! -L $secret_dir ]]; then
        printf 'CHAVES_TEMPORARIAS_REMOVIDAS=OK\n'
        secret_dir=''
        return 0
    fi
    printf 'CHAVES_TEMPORARIAS_REMOVIDAS=ERRO: confira o ambiente da sessão em tmpfs.\n' >&2
    return 1
}
on_exit() {
    local status=$?
    trap - EXIT
    if ! cleanup; then exit 1; fi
    exit "$status"
}
trap on_exit EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
date -u +%FT%TZ
"${git_check[@]}" rev-parse HEAD
df -h -- "$destination"
free -h
phase=restauracao
restore_status=0
signing_args=("$1" "$2" "$3")
if [[ -n ${4:-} ]]; then signing_args+=("$4"); fi
bash "$project/build/restore-signing.sh" "${signing_args[@]}" |
    tee "$session/signing.log" || restore_status=$?
envfile=$(sed -n 's/^PRIVATE_ENV=//p' "$session/signing.log")
if [[ $envfile =~ ^/run/prata-signing\.[[:alnum:]]{8}/build\.env$ ]]; then
    secret_dir=${envfile%/*}
fi
((restore_status == 0)) && [[ -n $secret_dir ]] || fail 'Restauração temporária das chaves falhou.'
phase=reempacotamento
repack_args=("$1" "$envfile")
if [[ -n ${PRATA_REUSE_REPACK:-} ]]; then repack_args+=("$PRATA_REUSE_REPACK"); fi
bash "$project/build/repack-live-installer.sh" "${repack_args[@]}" | tee "$session/repack-result.log"
phase=limpeza
cleanup
candidate=$(sed -n 's/^REPACK_INSTALADOR=OK CANDIDATE=//p' "$session/repack-result.log")
[[ -n $candidate ]]
phase=preparo_ovmf
bash "$ops/candidate-vm-qa.sh" prepare "$1" "${4:-}" "$candidate" | tee "$session/prepare-result.log"
date -u +%FT%TZ
df -h -- "$destination"
