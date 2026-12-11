#!/usr/bin/env python3
"""Select the exact binary instance recorded in the Target VDB.

Execute inside Target with its normal Portage configuration and public keyring.
The cache is read-only to this helper. Emit a manifest for a separate Replay cache.
"""

import argparse
from collections import defaultdict
import hashlib
from pathlib import Path
import sys

import portage
from portage.gpkg import gpkg
from portage.versions import cpv_getkey

IDENTITY = ("SLOT", "USE", "ABI_X86", "BUILD_ID", "BUILD_TIME", "repository", "CHOST", "CFLAGS", "CXXFLAGS")


def field(package, key):
    path = package / key
    return path.read_bytes().strip() if path.is_file() else b""


def normalize(key, value):
    if key in ("USE", "ABI_X86"):
        return b" ".join(sorted(set(value.split())))
    return value.strip()


def digest(path, algorithm):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algorithm).hexdigest()


def identity_differences(package, metadata):
    differences = []
    for key in IDENTITY:
        actual = field(package, key)
        # The VDB may not have a standalone ABI_X86 file. Check effective ABI
        # through USE in all cases, and compare the ABI_X86 field when available.
        if key in ("ABI_X86", "BUILD_ID", "BUILD_TIME", "CHOST", "CFLAGS", "CXXFLAGS") and not actual:
            continue
        if normalize(key, actual) != normalize(key, metadata.get(key, b"")):
            differences.append(key)
    return differences


def candidates(cache, wanted):
    grouped = defaultdict(set)
    for cpv in wanted:
        cp = cpv_getkey(cpv)
        group = cache / cp
        category = cache / cp.split("/", 1)[0]
        pf = cpv.split("/", 1)[1]
        for directory in (group, category):
            if not directory.is_dir() or not directory.resolve().is_relative_to(cache):
                continue
            for file in directory.glob(f"{pf}*.gpkg.tar"):
                if not file.is_file() or file.is_symlink() or file.resolve() != file:
                    continue
                if file.name != f"{pf}.gpkg.tar":
                    suffix = file.name.removeprefix(pf + "-").removesuffix(".gpkg.tar")
                    if not suffix.isascii() or not suffix.isdigit():
                        continue
                grouped[cpv].add(file)
    return grouped


def select(cache, vdb, wanted, *, describe=False):
    settings = portage.settings
    if "binpkg-ignore-signature" in settings.features:
        raise SystemExit("Portage está configurado para ignorar assinaturas de GPKGs.")
    grouped = candidates(cache, wanted)
    selected = []
    missing = []
    for cpv in sorted(wanted):
        package = vdb / cpv
        if not (package / "SLOT").is_file():
            raise SystemExit(f"CPV não instalado no Target: {cpv}")
        if not (field(package, "BUILD_TIME") or field(package, "BINPKGMD5")):
            print(f"{cpv}: VDB sem BUILD_TIME ou BINPKGMD5", file=sys.stderr)
            missing.append(cpv)
            continue
        matches = []
        errors = []
        for file in sorted(grouped[cpv]):
            try:
                binary = gpkg(settings, gpkg_file=str(file))
                data = binary.get_metadata()
            except (portage.exception.PortageException, OSError, ValueError) as exc:
                errors.append(f"{file.relative_to(cache)}: {type(exc).__name__}")
                continue
            identity = data.get("CATEGORY", b"").strip() + b"/" + data.get("PF", b"").strip()
            unequal = identity_differences(package, data)
            if identity != cpv.encode():
                unequal.append("CPV")
            recorded_md5 = field(package, "BINPKGMD5")
            if not unequal and recorded_md5 and digest(file, "md5").encode() != recorded_md5:
                unequal.append("BINPKGMD5")
            if describe or unequal:
                variant = " ".join(f"{key}={data.get(key, b'').decode(errors='replace').strip()!r}"
                                   for key in ("BUILD_ID", "BUILD_TIME", "USE", "ABI_X86"))
                print(f"{cpv} {file.relative_to(cache)} {variant} "
                      f"diferenças={','.join(unequal) or 'nenhuma'}", file=sys.stderr)
            if not unequal:
                expected_name = cpv.split("/", 1)[1]
                build_id = data.get("BUILD_ID", b"").strip()
                if build_id:
                    expected_name += "-" + build_id.decode("ascii")
                if file.name != expected_name + ".gpkg.tar":
                    errors.append(f"{file.relative_to(cache)}: caminho incompatível com BUILD_ID")
                    continue
                binary._verify_binpkg()
                fingerprint = digest(file, "sha256")
                matches.append((fingerprint, file))
        if errors:
            print("\n".join(errors), file=sys.stderr)
        if not matches or len({fingerprint for fingerprint, _ in matches}) != 1:
            why = "nenhum GPKG exato" if not matches else "mais de um GPKG com bytes distintos"
            print(f"{cpv}: {why}", file=sys.stderr)
            missing.append(cpv)
            continue
        fingerprint, file = matches[0]
        selected.append((fingerprint, file.relative_to(cache), cpv))
    if missing:
        raise SystemExit("Replay interrompido. Instância exata indisponível: " + ", ".join(missing))
    return selected


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--describe", action="store_true")
    parser.add_argument("--cache", type=Path, default=Path("/var/cache/binpkgs"))
    parser.add_argument("--vdb", type=Path, default=Path("/var/db/pkg"))
    parser.add_argument("cpvs", nargs="*")
    args = parser.parse_args()
    vdb = args.vdb.resolve(strict=True)
    wanted = set(args.cpvs) or {p.parent.relative_to(vdb).as_posix() for p in vdb.glob("*/*/SLOT")}
    if not wanted:
        raise SystemExit("A VDB do Target está vazia.")
    for cpv in wanted:
        if cpv_getkey(cpv) is None or ".." in Path(cpv).parts or cpv.count("/") != 1:
            raise SystemExit(f"CPV inválido: {cpv}")
    for fingerprint, path, cpv in select(args.cache.resolve(strict=True), vdb, wanted, describe=args.describe):
        print(f"{fingerprint}\t{path}\t{cpv}")


if __name__ == "__main__":
    main()
