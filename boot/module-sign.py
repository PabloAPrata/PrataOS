#!/usr/bin/env python3
"""Sign or verify Linux modules without changing their compression on failure."""

import argparse
from pathlib import Path
import re
import struct
import subprocess
import tempfile

MAGIC = b"~Module signature appended~\n"
FORMATS = {".gz": ("gzip", "-n"), ".xz": ("xz", "--check=crc32"), ".zst": ("zstd", "-q")}


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def require_sha256(signature):
    structure = run("openssl", "cms", "-cmsout", "-inform", "DER",
                    "-in", signature, "-print", capture_output=True).stdout
    # The single digest in SignedData and the single signer's digest must
    # both be SHA-256. The kernel trailer and modinfo do not encode this.
    for section, limit in ((b"digestAlgorithms:", b"encapContentInfo:"),
                           (b"signerInfos:", b"signedAttrs:")):
        _, found, remainder = structure.partition(section)
        field, end, _ = remainder.partition(limit)
        algorithms = re.findall(rb"^\s*algorithm:\s*(\S+)\s*\(", field, re.MULTILINE)
        if not found or not end or algorithms != [b"sha256"]:
            raise ValueError("CMS sem SHA-256 no SignedData ou no SignerInfo")


def split_signature(data):
    if not data.endswith(MAGIC):
        return data, None
    trailer = len(data) - len(MAGIC) - 12
    if trailer < 0 or data[trailer:trailer + 8] != b"\0\0\x02" + b"\0" * 5:
        raise ValueError("Cabeçalho de assinatura de módulo inválido")
    size, = struct.unpack_from(">I", data, trailer + 8)
    if not 0 < size < trailer:
        raise ValueError("Tamanho de assinatura inválido")
    return data[:trailer - size], data[trailer - size:trailer]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("certificate", type=Path)
    parser.add_argument("--key", type=Path)
    parser.add_argument("--sign-file", type=Path)
    args = parser.parse_args()
    if bool(args.key) != bool(args.sign_file):
        parser.error("--key e --sign-file devem ser informados juntos")
    modules = sorted(p for p in args.directory.rglob("*.ko*")
                     if p.name.endswith((".ko", ".ko.gz", ".ko.xz", ".ko.zst")))
    if not modules:
        parser.error("Nenhum módulo encontrado")
    for module in modules:
        if module.is_symlink() or not module.is_file():
            parser.error(f"Módulo não regular: {module}")
        compression = FORMATS.get(module.suffix)
        data = (run(compression[0], "-dc", "--", module, capture_output=True).stdout
                if compression else module.read_bytes())
        content, signature = split_signature(data)
        with tempfile.TemporaryDirectory(prefix=".prata-module-", dir=module.parent) as temporary:
            scratch = Path(temporary)
            unsigned = scratch / "unsigned"
            unsigned.write_bytes(content)
            if args.key:
                entry = scratch / "module"
                entry.write_bytes(content)
                run(args.sign_file, "sha256", args.key, args.certificate, entry)
                data = entry.read_bytes()
                content, signature = split_signature(data)
            if signature is None:
                parser.error(f"Módulo sem assinatura: {module}")
            cms = scratch / "signature"
            cms.write_bytes(signature)
            require_sha256(cms)
            run("openssl", "cms", "-verify", "-binary", "-inform", "DER",
                "-in", cms, "-content", unsigned, "-certfile", args.certificate,
                "-nointern", "-noverify", "-out", "/dev/null",
                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            if args.key:
                result = scratch / "result"
                if compression:
                    with result.open("wb") as writer:
                        run(*compression, "-c", entry, stdout=writer)
                else:
                    result.write_bytes(data)
                result.chmod(module.stat().st_mode & 0o777)
                result.replace(module)


if __name__ == "__main__":
    main()
