#!/usr/bin/env python3
"""Apply or compare the package inventory of the tested Live and Target."""

import argparse
import csv
import re
from pathlib import Path


LOCK = Path(__file__).resolve().parent.parent / "manifests/live-uefi-20261213"
FIELDS = ("cpv", "slot", "repository", "use", "abi_x86")
CPV = re.compile(r"[A-Za-z0-9_+.-]+/[A-Za-z0-9_+.-]+-[0-9][A-Za-z0-9_+.-]*")
REPOSITORY = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*")
FLAG = re.compile(r"[A-Za-z0-9_+][A-Za-z0-9_+@.-]*")


def load_lock(tree):
    with (LOCK / f"{tree}.tsv").open(encoding="utf-8", newline="") as file:
        reader = csv.DictReader(file, delimiter="\t")
        if tuple(reader.fieldnames or ()) != FIELDS:
            raise ValueError(f"Cabeçalho inválido em {tree}.tsv")
        rows = {}
        for row in reader:
            cpv = row["cpv"]
            if row["abi_x86"] == "-":
                row["abi_x86"] = ""
            if (not CPV.fullmatch(cpv) or cpv in rows
                    or not REPOSITORY.fullmatch(row["repository"])
                    or any(not FLAG.fullmatch(flag) for flag in row["use"].split())):
                raise ValueError(f"Entrada inválida em {tree}.tsv: {cpv}")
            rows[cpv] = row
    if not rows:
        raise ValueError(f"Inventário vazio em {tree}.tsv")
    return rows


def read_vdb(root):
    vdb = root / "var/db/pkg"
    records = {}
    for slot in vdb.glob("*/*/SLOT"):
        package = slot.parent
        cpv = package.relative_to(vdb).as_posix()
        abi = package / "ABI_X86"
        records[cpv] = {
            "cpv": cpv,
            "slot": slot.read_text().strip(),
            "repository": (package / "repository").read_text().strip(),
            "use": " ".join(sorted((package / "USE").read_text().split())),
            "abi_x86": " ".join(sorted(abi.read_text().split())) if abi.is_file() else "",
        }
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("atoms", "use", "verify", "sources"))
    parser.add_argument("tree")
    parser.add_argument("root", type=Path, nargs="?")
    args = parser.parse_args()
    if args.action == "sources":
        if args.root is not None:
            parser.error("Use sources com somente o diretório do repositório Gentoo.")
        repos = {"gentoo": Path(args.tree), "prata-desktop": LOCK.parents[1] / "overlays/prata-desktop"}
        missing = set()
        for tree in ("target", "live", "recovery"):
            for cpv, row in load_lock(tree).items():
                category, versioned = cpv.split("/", 1)
                repo = repos[row["repository"]]
                if not any((repo / category / versioned[:match.start()] / f"{versioned}.ebuild").is_file()
                           for match in re.finditer(r"-(?=[0-9])", versioned)):
                    missing.add(cpv)
        for cpv in sorted(missing):
            print(f"Ebuild ausente: {cpv}")
        return int(bool(missing))
    if args.tree not in ("target", "live", "recovery"):
        parser.error("Informe target, live ou recovery.")
    if (args.action == "verify") != (args.root is not None):
        parser.error("Informe a raiz somente com verify.")
    expected = load_lock(args.tree)
    if args.action == "verify":
        current = read_vdb(args.root)
        for cpv in sorted(expected.keys() - current.keys()):
            print(f"Pacote ausente: {cpv}")
        for cpv in sorted(current.keys() - expected.keys()):
            print(f"Pacote adicional: {cpv}")
        for cpv in sorted(current.keys() & expected.keys()):
            for field in FIELDS[1:]:
                if current[cpv][field] != expected[cpv][field]:
                    print(f"{cpv} {field}: esperado {expected[cpv][field]!r}, obtido {current[cpv][field]!r}")
        return int(current != expected)

    for cpv, row in expected.items():
        atom = f"={cpv}::{row['repository']}"
        print(f"{atom} -* {row['use']}".rstrip() if args.action == "use" else atom)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
