#!/usr/bin/env bash
# Use the root's Dracut and glibc. Normalize include paths only in its initdir.
set -euo pipefail
root=${1:?Informe a raiz}
: "${run:?Informe o diretório do RUN para registrar o Dracut}"
shift
shim=$(mktemp "$root/var/tmp/prata-ldconfig.XXXXXXXX")
log=$(mktemp "$run/logs/prata-dracut.XXXXXXXX")
trap 'rm -f -- "$shim"' EXIT
install -m700 boot/prata-ldconfig.sh "$shim"
bash build/personal-chroot.sh offline "$root" env "DRACUT_LDCONFIG=/var/tmp/${shim##*/}" \
    dracut "$@" 2>&1 | tee "$log"
if grep -Eq 'ldconfig exited ungracefully|ldconfig: need absolute file name' "$log"; then
    printf 'Dracut falhou ao preparar o cache de bibliotecas: %s\n' "$log" >&2
    exit 1
fi
