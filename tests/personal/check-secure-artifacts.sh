#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export LC_ALL=C
truncate -s 65536 "$work/data.img"
veritysetup format "$work/data.img" "$work/hash.img" > "$work/verity.txt"
hash=$(sed -n 's/^Root hash:[[:space:]]*//p' "$work/verity.txt")
[[ $hash =~ ^[a-f0-9]{64}$ ]]
veritysetup verify "$work/data.img" "$work/hash.img" "$hash"
printf tamper | dd of="$work/data.img" bs=1 seek=4097 conv=notrunc status=none
if veritysetup verify "$work/data.img" "$work/hash.img" "$hash" 2>/dev/null; then
    echo 'dm-verity aceitou um bloco alterado.' >&2
    exit 1
fi

# Detached CMS fixture using the same trailer format as the kernel sign-file.
for signer in accepted foreign; do
    openssl req -x509 -new -newkey rsa:2048 -nodes -sha256 -days 1 \
        -keyout "$work/$signer.key" -out "$work/$signer.pem" -subj "/CN=$signer/" 2>/dev/null
done
mkdir "$work/modules"
printf 'fixture module\n' > "$work/module"
openssl cms -sign -binary -in "$work/module" -signer "$work/accepted.pem" -inkey "$work/accepted.key" \
    -nocerts -noattr -outform DER -out "$work/signature"
python3 - "$work" <<'PY'
import gzip
from pathlib import Path
import struct
import sys

work = Path(sys.argv[1])
sig = (work / "signature").read_bytes()
module = (work / "module").read_bytes()
trailer = struct.pack(">8sI", b"\0\0\x02" + b"\0" * 5, len(sig)) + b"~Module signature appended~\n"
(work / "modules/fixture.ko.gz").write_bytes(gzip.compress(module + sig + trailer))
(work / "bad.ko.gz").write_bytes(gzip.compress(b"X" + module[1:] + sig + trailer))
PY
python3 boot/module-sign.py "$work/modules" "$work/accepted.pem"
if python3 boot/module-sign.py "$work/modules" "$work/foreign.pem" 2>/dev/null; then
    echo 'Verificador de módulos aceitou um certificado diferente.' >&2
    exit 1
fi
openssl cms -sign -binary -in "$work/module" -signer "$work/accepted.pem" -inkey "$work/accepted.key" \
    -md sha512 -nocerts -noattr -outform DER -out "$work/other-digest"
python3 - "$work" <<'PY'
from pathlib import Path
import gzip
import struct
import sys

work = Path(sys.argv[1])
signature = (work / "other-digest").read_bytes()
trailer = struct.pack(">8sI", b"\0\0\x02" + b"\0" * 5, len(signature))
(work / "modules/fixture.ko.gz").write_bytes(gzip.compress(
    (work / "module").read_bytes() + signature + trailer + b"~Module signature appended~\n"
))
PY
if python3 boot/module-sign.py "$work/modules" "$work/accepted.pem" 2>/dev/null; then
    echo 'Verificador de módulos aceitou CMS sem SHA-256.' >&2
    exit 1
fi
cp "$work/bad.ko.gz" "$work/modules/fixture.ko.gz"
if python3 boot/module-sign.py "$work/modules" "$work/accepted.pem" 2>/dev/null; then
    echo 'Verificador de módulos aceitou um módulo alterado.' >&2
    exit 1
fi
echo 'dm-verity e CMS para módulos: casos positivos e negativos passaram.'
