#!/usr/bin/env bash
# Read-only native audit. Print evidence and status, never key contents.
set +x
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/candidate-common.sh"
[[ $# -le 1 ]] || fail 'Uso: audit-installer-repack.sh [NATIVE_QA]'
check_destination
project=$(realpath -e -- "$ops/../..")
source "$project/config/dracut/95prata-verity/prata-live-root.sh"
source "$project/build/repack-installer-source.sh"

latest() {
    find "$destination" -maxdepth 1 -type d -name "$1" -printf '%T@ %p\n' |
        sort -nr | sed -n '1s/^[^ ]* //p'
}
session=${1:-$(latest 'prata-native-qa.*')}
session=$(realpath -e -- "$session")
[[ $session =~ ^"$destination"/prata-native-qa\.[[:alnum:]]{8}$ &&
    $(stat -c '%u:%a' "$session") == 0:700 && -f $session/signing.log ]] ||
    fail 'Sessão privada de homologação inválida.'
printf 'NATIVE_QA=%s\n' "$session"

envfile=$(sed -n 's/^PRIVATE_ENV=//p' "$session/signing.log")
[[ $envfile =~ ^/run/prata-signing\.[[:alnum:]]{8}/build\.env$ ]] ||
    fail 'A sessão não registrou um único ambiente temporário válido.'
tmp=${envfile%/*}
status=0
if [[ ! -e $tmp && ! -L $tmp ]]; then
    printf 'CHAVES_TEMPORARIAS_AUSENTES=OK\n'
else
    printf 'CHAVES_TEMPORARIAS_AUSENTES=FALHA (o diretório registrado ainda existe)\n' >&2
    status=1
fi
grep -E '^VALIDACAO_ASSINATURA=OK RUN=[0-9a-f]{12}\.[[:alnum:]]{8}$' "$session/signing.log"
if [[ -s $session/repack-result.log ]]; then
    repack=$(sed -n 's/^REPACK_ROOT=//p' "$session/repack-result.log")
else
    repack=''
fi
newest=$(latest 'prata-installer-repack.*')
printf 'REPACK_ROOT_MAIS_RECENTE=%s\n' "$newest"
[[ $repack =~ ^"$destination"/prata-installer-repack\.[[:alnum:]]{8}$ &&
    $(stat -c '%u:%a' "$repack") == 0:700 && -f $repack/repack.log ]] ||
    fail 'A sessão selecionada não aponta para uma tentativa válida.'
printf 'REPACK_ROOT=%s\n' "$repack"
if [[ $repack != "$newest" ]]; then
    printf 'O REPACK_ROOT acima pertence à sessão selecionada. Há outra tentativa mais recente.\n'
fi
grep -En 'Signature verification OK|REPACK_(FASE|FALHA|INSTALADOR)|(^|[[:space:]])(FAILURE|ERROR|FATAL)[[:space:]:]' \
    "$repack/repack.log" || :
stage=$repack/media/source-live
for file in esp uki kernel cmdline os-release squashfs verity; do
    if [[ -s $stage/$file && ! -L $stage/$file ]]; then
        printf 'LIVE_ARTEFATO=%s bytes=%s\n' "$file" "$(stat -c %s -- "$stage/$file")"
    else
        printf 'LIVE_ARTEFATO=%s ausente\n' "$file"
    fi
done
if [[ -d $repack/roots/live && ! -L $repack/roots/live ]]; then
    printf 'RAIZ_LIVE_ANTERIOR=PRESENTE (requer validação na retomada)\n'
fi
if [[ -s $stage/cmdline && -s $stage/kernel && -s $stage/os-release && ! -d $repack/roots/live ]]; then
    old_status=0
    tr -d '\000' < "$stage/cmdline" | prata_read_live_parameters >/dev/null || old_status=$?
    new_status=0
    prata_read_uki_live_parameters "$stage/cmdline" >/dev/null || new_status=$?
    printf 'CMDLINE_PARSER_ANTERIOR=%s CMDLINE_PARSER_CORRIGIDO=%s\n' "$old_status" "$new_status"
    if [[ $old_status == 1 && $new_status == 0 &&
          $(awk 'NF {line=$0} END {print line}' "$repack/repack.log") == 'Signature verification OK' ]]; then
        printf 'CAUSA_CONFIRMADA=build/repack-live-installer.sh:94 (1ce2f47)\n'
    fi
fi
exit "$status"
