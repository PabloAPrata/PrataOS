#!/usr/bin/env bash
# Archive a single offline, read-only filesystem tree and compare every byte of
# its decoded tar against a new stream from that same frozen source.
set +x
set -euo pipefail
umask 077
export LC_ALL=C
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $EUID == 0 && -t 0 && $# == 3 && $3 =~ ^[a-z0-9][a-z0-9._-]*$ ]] ||
    fail 'Uso como root em terminal: preformat-tree-backup.sh ORIGEM DIRETÓRIO_TOSHIBA NOME'
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/preformat-archive-tar.sh"
source "$script_dir/preformat-source.sh"
tree=$(realpath -e -- "$1")
dest=$(realpath -e -- "$2")
name=$3
[[ -d $tree && -d $dest && $tree != / ]] ||
    fail 'Informe uma montagem da origem feita offline e um diretório de backup existente.'
options=$(findmnt -T "$tree" -n -o OPTIONS)
fstype=$(findmnt -T "$tree" -n -o FSTYPE)
prata_require_readonly_source "$fstype" "$options"
origin=$(findmnt -T "$tree" -n -o SOURCE)
origin=${origin%%\[*}
origin_parent=$(lsblk -dn -o PKNAME -- "$origin" | xargs)
out_device=$(findmnt -T "$dest" -n -o SOURCE)
out_parent=$(lsblk -dn -o PKNAME -- "$out_device" | xargs)
[[ $origin == /dev/* && $out_device == /dev/* && $origin != "$out_device" && -n $origin_parent &&
    $(lsblk -dn -o MODEL -- "/dev/$origin_parent" | xargs) == 'Fanxiang S660 2TB' && -n $out_parent &&
    $(lsblk -dn -o MODEL -- "/dev/$out_parent" | xargs) == 'TOSHIBA MQ01ABD100' &&
    $(lsblk -dn -o TRAN -- "/dev/$out_parent" | xargs) == usb &&
    $(lsblk -dn -o FSTYPE -- "$out_device" | xargs) == ntfs ]] ||
    fail 'Use uma origem do Fanxiang e um destino NTFS no Toshiba USB.'
[[ $(stat -c '%u:%a' -- "$dest") == 0:700 ]] ||
    fail 'Na sessão Live, monte o Toshiba com acesso exclusivo a root (uid=0,gid=0,umask=0077).'
available=$(df -B1 --output=avail -- "$dest" | tail -n 1 | xargs)
reserve=$((20 * 1024**3))
((available > reserve)) || fail 'A reserva de 20 GiB no Toshiba não está disponível.'
payload_limit=$((available - reserve))
out_options=$(findmnt -T "$dest" -n -o OPTIONS)
[[ ,$out_options, == *,rw,* ]] || fail 'A montagem do Toshiba está somente leitura.'
# Btrfs SOURCE can include [/subvolume]. Reject any writable mount of the
# underlying partition even when the chosen view itself is read-only.
if findmnt -ln -o SOURCE,OPTIONS | awk -v dev="$origin" '
    {sub(/\[.*/, "", $1)}
    $1==dev && $2 ~ /(^|,)rw(,|$)/ {found=1}
    END {exit !found}
'; then
    fail 'A partição de origem ainda tem montagem gravável. Use a sessão Live/Recovery.'
fi
for tool in tar zstd gpg gpgconf prlimit cmp mkfifo sha256sum; do
    command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
done
[[ ! -e $dest/$name && ! -L $dest/$name ]] || fail 'Já existe um backup com esse nome.'
[[ $(findmnt -T /run -n -o FSTYPE) == tmpfs ]] || fail '/run precisa estar em tmpfs.'
export GPG_TTY
GPG_TTY=$(tty)
private=$(mktemp -d /run/prata-backup.XXXXXXXX)
left=''
right=''
finish() {
    local status=$?
    trap - EXIT
    if [[ -n $left ]]; then kill "$left" 2>/dev/null || :; fi
    if [[ -n $right ]]; then kill "$right" 2>/dev/null || :; fi
    if [[ -d $private/gpg ]]; then
        gpgconf --homedir "$private/gpg" --kill gpg-agent >/dev/null 2>&1 || :
    fi
    rm -rf --one-file-system -- "$private"
    exit "$status"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$private/gpg"
stage=$(mktemp -d "$dest/.pending-$name.XXXXXXXX")
printf 'BACKUP_EM_ANDAMENTO=%s\n' "$stage"
archive=$stage/archive.tar.zst.gpg
gpg_flags=(--homedir "$private/gpg" --no-symkey-cache)
prata_backup_tar "$tree" "$name" |
    zstd -q -T2 -3 -c |
    prlimit --fsize="$payload_limit:$payload_limit" -- gpg "${gpg_flags[@]}" --symmetric --cipher-algo AES256 --compress-algo none --output "$archive"
sync -f -- "$archive"

printf 'Comparando o arquivo cifrado com o fluxo completo da origem somente leitura.\n'
mkfifo "$private/source" "$private/backup"
prata_backup_tar "$tree" "$name" > "$private/source" &
left=$!
(
    gpg "${gpg_flags[@]}" --decrypt -- "$archive" | zstd -q -dc
) > "$private/backup" &
right=$!
compare_status=0
cmp -- "$private/source" "$private/backup" || compare_status=$?
left_status=0
right_status=0
wait "$left" || left_status=$?
left=''
wait "$right" || right_status=$?
right=''
((compare_status == 0 && left_status == 0 && right_status == 0)) ||
    fail 'A releitura integral divergiu ou um produtor falhou. A tentativa ficou em .pending.'

(
    cd "$stage"
    sha256sum -- archive.tar.zst.gpg > SHA256SUMS
    sha256sum --strict -c SHA256SUMS
)
sync -f -- "$stage"
mv -nT -- "$stage" "$dest/$name"
[[ ! -e $stage ]] || fail 'O nome final já foi ocupado. A tentativa verificada permanece em .pending.'
sync -f -- "$dest"
printf 'BACKUP_GRUPO_VERIFICADO=%s\n' "$dest/$name"
