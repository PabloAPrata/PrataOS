#!/usr/bin/env bash
# The public key and its fingerprint must come from outside the archive.
set -euo pipefail
export LC_ALL=C
[[ $# == 3 && $3 =~ ^[[:xdigit:]]{40}$ ]] || {
    printf 'Uso: verify-personal-archive.sh ARCHIVE CHAVE_PUBLICA FINGERPRINT\n' >&2
    exit 2
}
archive=$(realpath -e -- "$1")
keyring=$(realpath -e -- "$2")
[[ $keyring != "$archive/"* && -f $keyring ]]
cd "$archive"
[[ -f SHA256SUMS && ! -L SHA256SUMS && -f SHA256SUMS.sig && ! -L SHA256SUMS.sig ]]
gpgv --status-fd 1 --keyring "$keyring" SHA256SUMS.sig SHA256SUMS |
    awk -v key="${3^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
python3 - <<'PY'
from pathlib import Path, PurePosixPath
import re

base = Path.cwd()
paths = set()
for line in Path("SHA256SUMS").read_text().splitlines():
    match = re.fullmatch(r"[a-f0-9]{64}  (\./[A-Za-z0-9_.+@/\-]+)", line)
    if not match:
        raise SystemExit("Registro inválido no manifesto.")
    text = match[1]
    path = PurePosixPath(text)
    if ".." in path.parts or f"./{path.as_posix()}" != text or path in paths:
        raise SystemExit(f"Caminho inválido ou repetido: {text}")
    paths.add(path)
actual = set()
for item in base.rglob("*"):
    if item.is_symlink() or not (item.is_file() or item.is_dir()):
        raise SystemExit(f"Entrada não regular: {item.relative_to(base)}")
    if item.is_file():
        actual.add(item.relative_to(base))
actual.difference_update((PurePosixPath("SHA256SUMS"), PurePosixPath("SHA256SUMS.sig")))
if not paths or actual != paths:
    raise SystemExit("Arquivos do archive e manifesto divergem.")
PY
sha256sum --strict --quiet -c SHA256SUMS
printf 'ARCHIVE_VERIFICADO=%s\n' "$archive"
