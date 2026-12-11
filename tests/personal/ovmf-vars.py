#!/usr/bin/env python3
"""Initialize a blank, disposable OVMF authenticated variable store for QA."""

from pathlib import Path
import struct
import sys
from uuid import UUID

AUTH_STORE = UUID("aaf32c78-947b-439a-a180-2e144ec37792")
GLOBAL = UUID("8be4df61-93ca-11d2-aa0d-00e098032b8c")
DATABASE = UUID("d719b2cb-3d3a-4596-a3bc-dad00e67656f")
ENABLE = UUID("f0a30bc7-af08-4556-99c4-001009c93a44")
X509 = UUID("a5c059a1-94e4-4aa7-87b5-ab155c2bf072")
OWNER = UUID("b7c28079-8421-447a-b75d-75c9a81ecba1")


def certificate_list(path):
    entry = OWNER.bytes_le + Path(path).read_bytes()
    return X509.bytes_le + struct.pack("<III", 28 + len(entry), 0, len(entry)) + entry


def variable(name, vendor, data, attributes=0x27):
    name = (name + "\0").encode("utf-16le")
    timestamp = struct.pack("<HBBBBBBIhBB", 2025, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0)
    header = (struct.pack("<HBBIQ", 0x55aa, 0x3f, 0, attributes, 0) + timestamp
              + struct.pack("<III", 0, len(name), len(data)) + vendor.bytes_le)
    encoded = header + name + data
    return encoded + b"\xff" * (-len(encoded) % 4)


def main():
    template, output, platform, trusted, revoked, *extra = sys.argv[1:]
    image = bytearray(Path(template).read_bytes())
    store = image.index(AUTH_STORE.bytes_le)
    size, = struct.unpack_from("<I", image, store + 16)
    current = store + 28
    end = store + size
    if end > len(image) or any(value != 0xff for value in image[current:end]):
        raise ValueError("OVMF_VARS deve ser um template vazio em formato raw")
    payload = (variable("PK", GLOBAL, certificate_list(platform))
               + variable("KEK", GLOBAL, certificate_list(platform))
               + variable("db", DATABASE, b"".join(map(certificate_list, [trusted, revoked, *extra])))
               + variable("dbx", DATABASE, certificate_list(revoked))
               + variable("SecureBootEnable", ENABLE, b"\x01", 3))
    if current + len(payload) > end:
        raise ValueError("Variáveis não cabem no template OVMF")
    image[current:current + len(payload)] = payload
    with Path(output).open("xb") as writer:
        writer.write(image)


if __name__ == "__main__":
    main()
