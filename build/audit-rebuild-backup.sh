#!/usr/bin/env bash
# Read-only inventory for preserving PrataOS, without scanning personal data.
set +x
set -euo pipefail
export LC_ALL=C
[[ $EUID == 0 && ( $# == 2 || ( $# == 3 && $3 == --verify ) ) ]] || {
    printf 'Uso como root: %s PARTICAO_BUILD BACKUP_ANTERIOR [--verify]\n' "$0" >&2
    exit 2
}
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
exec unshare --mount --propagation private bash -s -- "$project" "$@" <<'SCRIPT'
set -euo pipefail
umask 077
fail() { printf '%s\n' "$*" >&2; exit 1; }
project=$1
source "$project/build/preformat-source.sh"
source_disk=$(realpath -e -- "$2")
old=$(realpath -e -- "$3")
mode=${4:-}
[[ -b $source_disk && -d $old ]] || fail 'Informe a partição Btrfs e o diretório do backup PrataOS.'
parent=$(lsblk -dn -o PKNAME -- "$source_disk" | xargs)
[[ -n $parent && $(lsblk -dn -o MODEL -- "/dev/$parent" | xargs) == 'Fanxiang S660 2TB' &&
    $(lsblk -dn -o LABEL -- "$source_disk" | xargs) == PrataOS-Build ]] ||
    fail 'A origem esperada é a partição PrataOS-Build do Fanxiang.'
device=$(findmnt -T "$old" -nro SOURCE)
parent=$(lsblk -dn -o PKNAME -- "$device" | xargs)
toshiba=$(findmnt -T "$old" -n -o TARGET)
[[ -n $parent && $old != "$toshiba" &&
    $(lsblk -dn -o MODEL -- "/dev/$parent" | xargs) == 'TOSHIBA MQ01ABD100' &&
    $(lsblk -dn -o TRAN -- "/dev/$parent" | xargs) == usb ]] ||
    fail 'Informe o diretório do backup anterior, dentro do Toshiba USB.'

[[ $(findmnt -T /run -nro FSTYPE) == tmpfs ]]
scratch=$(mktemp -d /run/prata-rebuild-audit.XXXXXXXX)
cleanup() {
    if mountpoint -q "$scratch/build"; then umount -- "$scratch/build" || return; fi
    rmdir -- "$scratch/build" "$scratch"
}
trap cleanup EXIT
mkdir "$scratch/build"
prata_mount_btrfs_inventory "$source_disk" "$scratch/build"
build=$scratch/build
id=fc47a513f623.RIUBwCTb
repack=prata-installer-repack.tmRwhKrE
run=$build/runs/$id
keys=/root/prata-signing-backup.npEIymkC

printf '%s\n' '=== Origem PrataOS ==='
df -B1 -T -- "$build" "$old"
for path in "$run/inputs" "$run/kernel" "$run/package-cache" "$run/output" "$run/logs" \
    "$build/secure-boot-seeds.Pspufi3c" "$build/candidates/$id" "$build/$repack/candidate" \
    "$keys/signing-keys.tar.gpg"; do
    if [[ -e $path ]]; then
        printf 'ORIGEM_PRESENTE %s\n' "${path#"$build"/}"
    else
        printf 'ORIGEM_AUSENTE %s\n' "${path#"$build"/}"
    fi
done
printf '\n=== Conjuntos localizados no backup anterior ===\n'
find "$old" -xdev -maxdepth 7 \
    \( -type d \( -name .git -o -name roots -o -name binpkgs -o -name gentoo \) -prune \) -o \
    \( -name "prata-inputs-$id" -o -name "$id" -o -name "$repack" -o -name 'secure-boot-seeds.*' \
        -o -name '*efi-tools*' -o -name "prata-signing-backup.*" -o -name '*.tar.*gpg' \
        -o -name '*.bundle' \) -printf '%y %P\n'

[[ $mode == --verify ]] || exit 0
keyring=$run/inputs/release.gpg
fingerprint=$(cat "$run/inputs/release-key")
[[ -f $keyring && $fingerprint =~ ^[[:xdigit:]]{40}$ ]] ||
    fail 'A origem precisa fornecer o chaveiro e o fingerprint fixado da release.'
verify_release() (
    cd "$1" || return
    gpgv --status-fd 1 --keyring "$keyring" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${fingerprint^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}' || return
    python3 - <<'PYCODE' || return
from pathlib import Path, PurePosixPath
import re
import stat

base = Path.cwd()
device = base.stat().st_dev
seen = set()
for line in (base / "SHA256SUMS").read_bytes().splitlines():
    match = re.fullmatch(rb"[a-f0-9]{64}  (\./[^\x00]+)", line)
    if not match:
        raise SystemExit("Linha inválida no manifesto da candidata.")
    name = match[1].decode("utf-8", errors="surrogateescape")
    relative = PurePosixPath(name)
    if ".." in relative.parts or "./" + relative.as_posix() != name or name in seen:
        raise SystemExit("Caminho inválido ou repetido no manifesto da candidata.")
    seen.add(name)
    path = base / relative
    meta = path.lstat()
    if path.resolve(strict=True) != path or meta.st_dev != device or not stat.S_ISREG(meta.st_mode):
        raise SystemExit(f"Arquivo fora da cópia regular no Toshiba: {name}")
if not seen:
    raise SystemExit("Manifesto da candidata vazio.")
PYCODE
    sha256sum --strict --quiet -c SHA256SUMS
)

found=$(find "$old" -xdev -maxdepth 5 -type d -name "prata-inputs-$id" -print -quit)
if [[ -n $found ]] && bash "$project/build/verify-personal-archive.sh" "$found" "$keyring" "$fingerprint"; then
    if [[ -s $found/distfiles.required ]]; then
        printf 'COBERTURA_INSUMOS=MANIFESTO_VALIDO_LISTA_PRESENTE\n'
    else
        printf 'COBERTURA_INSUMOS=MANIFESTO_VALIDO_FILA_DISTFILES_PENDENTE\n'
    fi
else
    printf 'COBERTURA_INSUMOS=NAO_CONFIRMADA\n'
fi

for edition in original corrigida; do
    case "$edition" in
        original) ref=$build/candidates/$id; suffix=*/candidates/$id ;;
        corrigida) ref=$build/$repack/candidate; suffix=*/$repack/candidate ;;
    esac
    found=$(find "$old" -xdev -maxdepth 7 -type d -path "$suffix" -print -quit)
    if [[ -n $found && -f $ref/SHA256SUMS && -f $found/SHA256SUMS ]] &&
        cmp -s -- "$found/SHA256SUMS" "$ref/SHA256SUMS" && verify_release "$found"; then
        printf 'CANDIDATA_%s=VERIFICADA\n' "${edition^^}"
    else
        printf 'CANDIDATA_%s=NAO_CONFIRMADA\n' "${edition^^}"
    fi
done

found=$(find "$old" -xdev -maxdepth 7 -type f -name signing-keys.tar.gpg -print -quit)
if [[ -n $found && -f $keys/signing-keys.tar.gpg && -f ${found%/*}/SHA256SUMS ]] &&
    cmp -s -- "$found" "$keys/signing-keys.tar.gpg" &&
    (cd "${found%/*}"
        awk '$2=="signing-keys.tar.gpg" {print; ++n} END {exit n!=1}' SHA256SUMS | sha256sum --strict -c -
    ); then
    printf 'CHAVES_CIFRADAS=BYTES_VERIFICADOS\n'
else
    printf 'CHAVES_CIFRADAS=NAO_CONFIRMADAS\n'
fi
printf '%s\n' 'RECUPERACAO_CHAVE_GPG=REQUER_PROVA_SEPARADA'
SCRIPT
