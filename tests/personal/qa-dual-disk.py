#!/usr/bin/env python3
"""Create or verify a synthetic dual-boot fixture made only of regular files."""
import hashlib
import json
from pathlib import Path
import stat
import subprocess
import sys
from tempfile import TemporaryDirectory

GIB = 1024**3
MIB = 1024**2
ESP = "C12A7328-F81F-11D2-BA4B-00A0C93EC93B"
WINDOWS = "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7"
PRATA = "4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709"


def command(*args, **kwargs):
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE, **kwargs).stdout


def snapshot(path, count):
    if not stat.S_ISREG(path.lstat().st_mode) or path.name != "prata-dual.raw":
        raise ValueError("O ensaio requer um arquivo virtual regular.")
    table = json.loads(command("sfdisk", "--json", path))["partitiontable"]
    partitions = table.pop("partitions")
    result = {"table": table, "partitions": partitions[:count], "sha256": []}
    with path.open("rb") as disk:
        for part in partitions[:count]:
            disk.seek(part["start"] * table["sectorsize"])
            remaining = part["size"] * table["sectorsize"]
            digest = hashlib.sha256()
            while remaining:
                chunk = disk.read(min(MIB, remaining))
                if not chunk:
                    raise ValueError("Imagem virtual truncada.")
                digest.update(chunk)
                remaining -= len(chunk)
            result["sha256"].append(digest.hexdigest())
    return result, partitions


def create(path):
    with path.open("xb") as disk:
        disk.truncate(64 * GIB)
    command("sfdisk", "--wipe", "never", "--wipe-partitions", "never", path,
            input=f'label: gpt\nsize=128MiB,type={ESP},name="ESP Windows QA"\n'
                  f'size=64MiB,type={WINDOWS},name="Dados Windows QA"\n')
    with TemporaryDirectory(dir=path.parent) as directory:
        fat = Path(directory) / "windows.fat"
        with fat.open("xb") as image:
            image.truncate(128 * MIB)
        command("mkfs.fat", "-F", "32", "-n", "WIN_QA", fat)
        marker = Path(directory) / "qa.txt"
        marker.write_text("ESP Windows sintética. Preservar todos os bytes.\n")
        command("mcopy", "-i", fat, marker, "::/qa.txt")
        table, _ = snapshot(path, 2)
        with path.open("r+b") as disk, fat.open("rb") as source:
            disk.seek(table["partitions"][0]["start"] * 512)
            while chunk := source.read(MIB):
                disk.write(chunk)
            disk.seek(table["partitions"][1]["start"] * 512)
            disk.write(b"Prata QA - dados Windows preexistentes\n")
    return snapshot(path, 2)[0]


def main():
    mode, directory = sys.argv[1:]
    if mode not in ("create", "unchanged", "installed"):
        raise ValueError("Use create, unchanged ou installed.")
    path = Path(directory).resolve(strict=True) / "prata-dual.raw"
    state = path.with_suffix(".json")
    if mode == "create":
        with state.open("x") as record:
            json.dump(create(path), record)
        return
    expected = json.loads(state.read_text())
    actual, partitions = snapshot(path, 2)
    if actual != expected:
        raise ValueError("GPT ou conteúdo das partições Windows foi modificado.")
    added = partitions[2:]
    wanted = [ESP, PRATA] if mode == "installed" else []
    if [p["type"].upper() for p in added] != wanted:
        raise ValueError("O conjunto das partições adicionadas diverge do esperado.")
    if mode == "installed":
        for part, kind in zip(added, ("vfat", "btrfs")):
            sector = actual["table"]["sectorsize"]
            current = command("blkid", "-p", "-O", str(part["start"] * sector),
                              "-S", str(part["size"] * sector), "-s", "TYPE", "-o", "value", path).strip()
            if current != kind:
                raise ValueError(f"Filesystem novo inesperado: {current}.")
    print("GPT_DUAL_QA=OK " + mode)


if __name__ == "__main__":
    main()
