"""Collect cached distfiles whose bytes match an authenticated ebuild Manifest."""

from collections import defaultdict
import hashlib
from pathlib import Path
import re
import subprocess
import sys

NAME = re.compile(r"[A-Za-z0-9_+@-][A-Za-z0-9_.+@-]*")


def checksums(repository):
    entries = defaultdict(set)
    for manifest in repository.glob("*/*/Manifest"):
        if manifest.is_symlink():
            raise ValueError(f"Manifest em link simbólico: {manifest}")
        for line in manifest.read_text().splitlines():
            fields = line.split()
            if len(fields) < 5 or fields[0] != "DIST":
                continue
            _, name, size, *hashes = fields
            for algorithm, digest in zip(hashes[::2], hashes[1::2]):
                if algorithm == "SHA512" and NAME.fullmatch(name):
                    entries[name].add((int(size), digest.lower()))
    return entries


def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha512").hexdigest()


def collect(out, repositories, caches, required):
    entries = defaultdict(set)
    for repository in repositories:
        for name, hashes in checksums(repository).items():
            entries[name].update(hashes)
    verified = {}
    for cache in caches:
        if not cache.is_dir():
            continue
        for source in sorted(cache.iterdir()):
            name = source.name
            if name not in entries or source.is_symlink() or not source.is_file():
                continue
            size = source.stat().st_size
            if not any(s == size for s, _ in entries[name]):
                print(f"REJEITADO tamanho {name}", file=sys.stderr)
                continue
            source_digest = digest(source)
            if (size, source_digest) not in entries[name]:
                print(f"REJEITADO SHA512 {name}", file=sys.stderr)
                continue
            if name in verified:
                if verified[name] != source_digest:
                    raise ValueError(f"dois arquivos autenticados com o mesmo nome: {name}")
                continue
            target = out / name
            subprocess.run(["cp", "--reflink=auto", "--", source, target], check=True)
            if digest(target) != source_digest:
                raise ValueError(f"cópia divergente: {name}")
            verified[name] = source_digest
            print(f"{source_digest}  ./{name}")
    if not verified:
        raise ValueError("nenhum distfile autenticado")
    if required is not None:
        wanted = set(required.read_text().splitlines())
        if not wanted or any(not NAME.fullmatch(name) for name in wanted):
            raise ValueError("lista obrigatória inválida")
        if missing := wanted - verified.keys():
            raise ValueError(f"distfiles obrigatórios ausentes: {', '.join(sorted(missing))}")
        print("Cobertura conferida contra a lista fornecida.", file=sys.stderr)
    else:
        print("Cobertura da fila não aferida: lista obrigatória ausente.", file=sys.stderr)


if __name__ == "__main__":
    out, gentoo, overlay = map(Path, sys.argv[1:4])
    required = Path(sys.argv[4]) if sys.argv[4] else None
    collect(out, (gentoo, overlay), map(Path, sys.argv[5:]), required)
