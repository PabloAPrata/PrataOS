#!/usr/bin/env bash
# Read-only gate for the dedicated Gentoo workstation disk.
set -euo pipefail
export LC_ALL=C
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# == 1 && $1 == /dev/disk/by-id/nvme-* && -L $1 ]] ||
    fail 'Informe o identificador persistente /dev/disk/by-id/nvme-* do Fanxiang.'
disk=$(realpath -e -- "$1")
[[ -b $disk && $(lsblk -dnro TYPE "$disk") == disk ]] || fail 'O identificador não aponta para um disco inteiro.'
model=$(lsblk -dnro MODEL "$disk" | xargs)
size=$(lsblk -bdnro SIZE "$disk")
[[ ${model,,} == 'fanxiang s660 2tb' && $size == 2000398934016 ]] ||
    fail 'O modelo e a capacidade não conferem com o Fanxiang S660 identificado.'
if lsblk -dnro MODEL | grep -Fi 'KINGSTON SNV2S500G' >/dev/null; then
    fail 'O Kingston do Windows ainda está conectado.'
fi
[[ $(lsblk -nro TYPE "$disk") == disk ]] || fail 'O Fanxiang contém partições ou mapeamentos.'
[[ -z $(lsblk -nro MOUNTPOINTS "$disk") ]] || fail 'O Fanxiang está montado.'
[[ $(lsblk -dnro RO "$disk") == 0 ]] || fail 'O Fanxiang está somente leitura.'
vars=/sys/firmware/efi/efivars
global=8be4df61-93ca-11d2-aa0d-00e098032b8c
secure_state=$(od -An -tu1 -j4 -N1 "$vars/SecureBoot-$global" | xargs)
setup_mode=$(od -An -tu1 -j4 -N1 "$vars/SetupMode-$global" | xargs)
[[ $secure_state == 1 && $setup_mode == 0 ]] || fail 'Inicie a mídia confiável com Secure Boot ativo e SetupMode=0.'
signatures=$(wipefs --no-act --noheadings --output TYPE -- "$disk")
while read -r signature; do
    case "${signature,,}" in
        ''|gpt|pmbr) ;;
        *) fail "Assinatura inesperada no Fanxiang: $signature. Preserve o disco para inspeção." ;;
    esac
done <<< "$signatures"
wipefs --no-act -- "$disk"
printf 'FANXIANG_IDENTIFICADO_KINGSTON_ISOLADO=OK\n'
