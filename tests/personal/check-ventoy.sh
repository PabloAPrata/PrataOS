#!/usr/bin/env bash
set -euo pipefail
source config/dracut/95prata-verity/prata-ventoy.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
python3 - "$work" <<'PY'
from pathlib import Path
import struct
import sys

root = Path(sys.argv[1])
def fixture(name, path, bad=None):
    data = bytearray(512)
    data[:16] = b"  www.ventoy.net"
    data[17:33] = bytes.fromhex("00112233445566778899aabbccddeeff")
    struct.pack_into("<HH", data, 41, 1, 0)
    data[45:45 + len(path)] = path
    struct.pack_into("<Q", data, 429, 6720012345)
    data[16] = -sum(data) % 256
    if bad is not None:
        data[bad] ^= 1
    (root / name).write_bytes(b"\x06\0\0\0" + data)

fixture("good", "/Distros/Prata OS edição.iso".encode())
fixture("bad-checksum", b"/Prata.iso", 511)
fixture("traversal", b"/ISO/../Prata.iso")
fixture("control", b"/ISO/Prata\n.iso")
fixture("relative", b"ISO/Prata.iso")
fixture("unterminated", b"/" + b"a" * 383)
PY
result=$(ventoy_parameters "$work/good")
[[ $result == $'00112233445566778899aabbccddeeff\n1\n0\n6720012345\n/Distros/Prata OS edição.iso' ]]
for file in bad-checksum traversal control relative unterminated; do
    if ventoy_parameters "$work/$file"; then
        printf 'Parâmetro Ventoy inválido aceito: %s\n' "$file" >&2
        exit 1
    fi
done
cp "$work/good" "$work/truncated"
truncate -s 515 "$work/truncated"
! ventoy_parameters "$work/truncated"

blkid() { [[ $* == '-p -s TYPE -o value -- /dev/fake' ]] && printf '%s\n' "${type:-exfat}"; }
mount() { printf '%s\n' "$*"; }
[[ $(ventoy_mount 0 /dev/fake /test) == '-t exfat -o ro,nodev,nosuid,noexec,nosymfollow -- /dev/fake /test' ]]
[[ $(type=ext4 ventoy_mount 2 /dev/fake /test) == '-t ext4 -o ro,nodev,nosuid,noexec,nosymfollow,noload -- /dev/fake /test' ]]
! ventoy_mount 1 /dev/fake /test
