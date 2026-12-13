#!/usr/bin/env python3
"""Select exact regular files from a zstd-compressed tar stream."""

import os
from pathlib import Path, PurePosixPath
import re
import shutil
import sys
import tarfile


def extract(selection, destination, modules, probe=False):
    sys.path.insert(0, str(modules))
    import zstandard

    if probe:
        if not re.fullmatch(r"var/tmp/prata-inputs/release-signing/private-keys-v1\.d/[0-9A-F]{40}\.key", str(selection)):
            raise ValueError("Caminho inválido para a prova de assinatura.")
        requested = {str(selection)}
        requested.update(f"var/tmp/prata-inputs/{name}" for name in ("signing-test.txt", "signing-test.txt.sig"))
    else:
        requested = set(Path(selection).read_text(encoding="ascii").splitlines())
    if not requested or any(not re.fullmatch(r"[A-Za-z0-9_+@=.-]+(?:/[A-Za-z0-9_+@=.-]+)*", name)
                            or any(part in (".", "..") for part in name.split("/")) for name in requested):
        raise ValueError("A seleção contém caminhos inválidos.")
    if os.name == "nt":
        # Support the archived Gentoo paths without changing Windows policy.
        destination = Path("\\\\?\\" + str(destination.resolve()))
    remaining = requested.copy()
    protected = b""
    with zstandard.ZstdDecompressor().stream_reader(sys.stdin.buffer, read_across_frames=True) as stream:
        with tarfile.open(fileobj=stream, mode="r|", bufsize=1024 * 1024, ignore_zeros=True) as archive:
            while member := archive.next():
                archive.members.clear()
                name = member.name.removeprefix("./")
                if name not in requested:
                    continue
                if name not in remaining or not member.isfile():
                    raise ValueError("Um membro selecionado está duplicado ou não é um arquivo regular.")
                if probe and name == str(selection):
                    if not 0 < member.size <= 32768:
                        raise ValueError("Tamanho inesperado para o objeto de chave protegida.")
                    with archive.extractfile(member) as reader:
                        protected = reader.read()
                    if not re.match(rb"(?:(?!Key:)[A-Za-z][\w-]*:[^\r\n]*\r?\n)*"
                                    rb"(?:Key:[ \t]*)?\((?:21:)?protected-private-key(?=[\s(])", protected):
                        protected = b""
                else:
                    archived = PurePosixPath(name)
                    if probe and member.size > 32768:
                        raise ValueError("Tamanho inesperado para o desafio arquivado.")
                    destination_file = destination / archived.name if probe else destination.joinpath(*archived.parts)
                    destination_file.parent.mkdir(parents=True, exist_ok=True)
                    with archive.extractfile(member) as reader, destination_file.open("xb") as output:
                        shutil.copyfileobj(reader, output, length=1024 * 1024)
                remaining.remove(name)
        while stream.read(1024 * 1024):
            pass
    if remaining:
        raise ValueError(f"{len(remaining)} membros selecionados ficaram ausentes.")
    if probe:
        sys.stdout.buffer.write(protected)
    else:
        print(len(requested))


if __name__ == "__main__":
    if sys.argv[1:2] == ["--release-probe"]:
        extract(sys.argv[2], Path(sys.argv[4]), Path(sys.argv[3]), probe=True)
    else:
        extract(*(Path(arg) for arg in sys.argv[1:]))
