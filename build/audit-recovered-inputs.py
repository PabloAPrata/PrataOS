#!/usr/bin/env python3
"""Offline audit of explicitly selected public build inputs from the backup."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from collections import Counter, defaultdict
from contextlib import contextmanager
import csv
import hashlib
import lzma
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import tarfile
import tempfile
import zlib

import zstandard


PROJECT = Path(__file__).resolve().parents[1]
HASHES = {"BLAKE2B": "blake2b", "SHA512": "sha512", "SHA256": "sha256"}
FIELDS = ("CATEGORY", "PF", "SLOT", "USE", "ABI_X86", "BUILD_ID", "BUILD_TIME", "repository",
          "CHOST", "CFLAGS", "CXXFLAGS", "RUSTFLAGS")
NVIDIA = re.compile(r"nvidia(?:[-_](?:drm|modeset|uvm|peermem))?\.ko(?:\.(?:zst|xz|gz))?$")
OPTIONAL_X86 = re.compile(r"(?:^|\s)-m(?:avx[\w.]*|ssse3|sse3|sse4[\w.]*|aes|bmi2?|f16c|fma4?|lzcnt|popcnt|sha)\b")
GENTOO_STAGE_SIGNER = b"13EBBDBEDE7A12775DFDB1BABB572E0E2D182910"
PRATA_RELEASE_SIGNER = "13B8F5DD20CBE688F0D65BB2F5B6F9CB4307A0DC"


def digests(stream, algorithms):
    hashes = {name: hashlib.new(HASHES.get(name, name)) for name in set(algorithms)}
    size = 0
    while block := stream.read(1024 * 1024):
        size += len(block)
        for obj in hashes.values():
            obj.update(block)
    return size, {name: obj.hexdigest() for name, obj in hashes.items()}


def manifest_rows(text, tag):
    for line in text.splitlines():
        parts = line.split()
        if parts and parts[0] == tag:
            if len(parts) < 5 or len(parts) % 2 != 1:
                raise ValueError("Manifesto tem registro incompleto")
            hashes = {k: v.lower() for k, v in zip(parts[3::2], parts[4::2]) if k in HASHES}
            if not hashes:
                raise ValueError("Manifesto sem hash reconhecido")
            yield parts[1], int(parts[2]), hashes


def plain_manifest(data):
    start = b"-----BEGIN PGP SIGNED MESSAGE-----"
    middle = b"\n-----BEGIN PGP SIGNATURE-----"
    data = data.replace(b"\r\n", b"\n")
    if not data.startswith(start):
        return data.decode("utf-8"), False
    _, blank, rest = data.partition(b"\n\n")
    if not blank or middle not in rest:
        raise ValueError("Manifesto OpenPGP malformado")
    clear = rest.partition(middle)[0]
    return re.sub(rb"(?m)^- ", b"", clear).decode("utf-8"), True


def trusted_signature(data, args):
    if not args.keyring:
        return "chaveiro não fornecido"
    result = subprocess.run(
        [args.gpgv, "--keyring", args.keyring, "--status-fd", "1", "-"], input=data,
        capture_output=True, timeout=40, check=False,
    )
    valid = re.findall(rb"(?m)^\[GNUPG:\] VALIDSIG (.+)$", result.stdout)
    fingerprints = {fp.upper().encode("ascii") for fp in args.binhost_signer}
    if b"[GNUPG:] NO_PUBKEY" in result.stdout:
        return "chave de assinatura ausente"
    if result.returncode or len(valid) != 1:
        return "assinatura inválida ou chave ausente"
    words = valid[0].split()
    if not fingerprints.intersection((words[0], words[-1])):
        return "assinatura válida, identidade sem âncora aprovada"
    return "assinatura Gentoo verificada"


def manifest_members(archive, members, args):
    manifests = [m for m in members.values() if PurePosixPath(m.name).name == "Manifest"]
    if len(manifests) != 1 or manifests[0].size > 4 * 1024 * 1024:
        raise ValueError("GPKG sem Manifesto único")
    data = archive.extractfile(manifests[0]).read()
    text, signed = plain_manifest(data)
    result = trusted_signature(data, args) if signed else "sem assinatura no Manifesto"
    expected = set(members) - {manifests[0].name}
    for name, size, hashes in manifest_rows(text, "DATA"):
        entry = name if name in expected else f"{manifests[0].name.rpartition('/')[0]}/{name}"
        if entry not in expected:
            raise ValueError("Manifesto tem registro duplicado ou excedente")
        expected.remove(entry)
        if digests(archive.extractfile(members[entry]), hashes) != (size, hashes):
            raise ValueError("Hash interno do GPKG diverge")
    if expected:
        raise ValueError("GPKG com membros fora do manifesto")
    return result


@contextmanager
def inner_archive(archive, member):
    with archive.extractfile(member) as raw:
        if member.name.endswith(".zst"):
            with zstandard.ZstdDecompressor().stream_reader(raw, closefd=False) as stream:
                with tarfile.open(fileobj=stream, mode="r|") as inner:
                    yield inner
        else:
            with tarfile.open(fileobj=raw, mode="r|*") as inner:
                yield inner


def match_vdb(path, cpv, info, root, package_md5):
    origin = PurePosixPath(path.relative_to(root).as_posix()).parts
    try:
        i = origin.index("roots")
        tree = origin[i + 1]
    except (ValueError, IndexError):
        return "-", "árvore não identificada"
    expected_tree = "target" if "binpkgs-target" in origin else tree
    prefix = root.joinpath(*origin[:i + 1], expected_tree, "var", "db", "pkg")
    base = prefix.joinpath(*PurePosixPath(cpv).parts)
    if not (base / "SLOT").is_file():
        return expected_tree, "CPV ausente do VDB da árvore"
    recorded = base / "BINPKGMD5"
    if recorded.is_file() and recorded.read_text(encoding="ascii").strip().lower() != package_md5:
        return expected_tree, "VDB divergente em BINPKGMD5"
    if not recorded.is_file() and not (base / "BUILD_TIME").is_file():
        return expected_tree, "VDB sem identidade da instância"
    for key in ("SLOT", "USE", "ABI_X86", "BUILD_ID", "BUILD_TIME", "repository", "CHOST", "CFLAGS", "CXXFLAGS",
                "RUSTFLAGS"):
        f = base / key
        if not f.is_file():
            continue
        saved = f.read_text(encoding="utf-8", errors="replace").strip()
        current = info.get(key, "")
        if key in ("USE", "ABI_X86"):
            saved, current = set(saved.split()), set(current.split())
        if saved != current:
            return expected_tree, f"VDB divergente em {key}"
    return expected_tree, "VDB compatível"


def audit_package(path, args):
    short = path.relative_to(args.root).as_posix()
    try:
        with path.open("rb") as stream:
            # MD5 is used only to match the legacy instance identifier in the VDB.
            _, outer = digests(stream, ("SHA256", "md5"))
        with tarfile.open(path, "r:") as archive:
            entries = archive.getmembers()
            members = {entry.name: entry for entry in entries}
            if len(members) != len(entries) or any(not x.isfile() for x in entries):
                raise ValueError("GPKG tem membros duplicados ou não regulares")
            if sum(m.name.rsplit("/", 1)[-1] == "gpkg-1" for m in entries) != 1:
                raise ValueError("Marcador GPKG ausente ou duplicado")
            trust = manifest_members(archive, members, args)
            if trust in ("assinatura inválida ou chave ausente", "chave de assinatura ausente"):
                raise ValueError(trust)
            metadata, = [m for m in entries if re.search(r"/metadata\.tar(?:\.[a-z0-9]+)?$", m.name)]
            image, = [m for m in entries if re.search(r"/image\.tar(?:\.[a-z0-9]+)?$", m.name)]
            info = {}
            with inner_archive(archive, metadata) as tar:
                for m in tar:
                    name = PurePosixPath(m.name)
                    if name.parent.as_posix() in ("metadata", ".") and name.name in FIELDS and m.isfile():
                        if name.name in info or m.size > 64 * 1024:
                            raise ValueError("Campo de metadados inválido")
                        info[name.name] = tar.extractfile(m).read().decode("utf-8").strip()
            cpv = f"{info['CATEGORY']}/{info['PF']}"
            if not re.fullmatch(r"[\w.+-]+/[\w.+-]+", cpv, flags=re.ASCII):
                raise ValueError("CPV inválido")
            tree, verdict = match_vdb(path, cpv, info, args.root, outer["md5"])
            flags = " ".join(info.get(key, "") for key in ("CFLAGS", "CXXFLAGS"))
            march = set(re.findall(r"-march=([\w.+-]+)", flags))
            if tree in ("live", "recovery"):
                rust = info.get("RUSTFLAGS", "")
                rust_arch = set(re.findall(r"-C\s*target-cpu=([\w.+-]+)", rust))
                baseline = {"x86-64", "generic"}
                if (march | rust_arch) - baseline or OPTIONAL_X86.search(flags):
                    verdict = "perfil genérico incompatível"
            modules = []
            if info["PF"].startswith("nvidia-drivers-"):
                with inner_archive(archive, image) as tar:
                    for m in tar:
                        if m.isfile() and NVIDIA.fullmatch(PurePosixPath(m.name).name):
                            modules.append(m.name)
            return (short, cpv, info.get("BUILD_ID", ""), tree, ",".join(sorted(march)), info.get("ABI_X86", ""),
                    outer["SHA256"], trust, verdict, ",".join(modules))
    except (OSError, ValueError, KeyError, EOFError, tarfile.TarError, lzma.LZMAError, zlib.error,
            zstandard.ZstdError, subprocess.SubprocessError) as exc:
        return (short, "", "", "", "", "", "", "auditoria recusada", str(exc), "")


def source_manifests(repo, git):
    lock = (PROJECT / "manifests/gentoo-repository.lock").read_text(encoding="ascii")
    pins = re.findall(r"(?m)^snapshot_commit=([a-f0-9]{40})$", lock)
    if len(pins) != 1:
        raise ValueError("O lock do Gentoo precisa conter um commit fixado.")
    base = [git, "-C", str(repo)]
    tree = subprocess.check_output(base + ["ls-tree", "-r", "-z", pins[0]])
    objects = sorted({entry.split(b"\t", 1)[0].split()[2] for entry in tree.split(b"\0")
                      if entry.endswith(b"/Manifest")})
    index = defaultdict(list)
    with subprocess.Popen(base + ["cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        for obj in objects:
            proc.stdin.write(obj + b"\n")
            proc.stdin.flush()
            digest, kind, length = proc.stdout.readline().split()
            if digest != obj or kind != b"blob":
                raise ValueError("Git não devolveu o Manifesto fixado")
            data = proc.stdout.read(int(length))
            if proc.stdout.read(1) != b"\n":
                raise ValueError("Leitura do Manifesto incompleta")
            for name, size, hashes in manifest_rows(data.decode("utf-8"), "DIST"):
                index[name].append((size, hashes))
        proc.stdin.close()
        if proc.wait():
            raise ValueError("Git não completou a leitura dos manifestos")
    return index


def audit_distfile(path, base, index):
    candidates = [item for item in index.get(path.name, ()) if item[0] == path.stat().st_size]
    if not candidates:
        outcome = "tamanho divergente" if path.name in index else "fora dos Manifestos fixados"
    else:
        with path.open("rb") as stream:
            _, found = digests(stream, (key for _, hashes in candidates for key in hashes))
        outcome = ("hashes conferem" if any(all(found[k] == v for k, v in hashes.items())
                                           for _, hashes in candidates) else "hash divergente")
    return (path.relative_to(base).as_posix(), path.stat().st_size, outcome)


def report(path, headers, rows):
    temporary = path.with_suffix(".partial")
    status_column = headers.index("compatibilidade" if "compatibilidade" in headers else "veredito")
    stats = Counter()
    with temporary.open("x", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, delimiter="\t")
        writer.writerow(headers)
        for row in rows:
            writer.writerow(row)
            stats[row[status_column]] += 1
    temporary.replace(path)
    return stats


def coverage(path, root):
    compatible = defaultdict(set)
    trusted = defaultdict(set)
    with path.open(encoding="utf-8", newline="") as stream:
        for row in csv.DictReader(stream, delimiter="\t"):
            if row["compatibilidade"] != "VDB compatível":
                continue
            parts = PurePosixPath(row["path"]).parts
            prefix = "/".join(parts[:parts.index("roots")])
            key = prefix, row["arvore"]
            compatible[key].add(row["CPV"])
            if row["autenticidade"] == "assinatura Gentoo verificada":
                trusted[key].add(row["CPV"])
    for target in sorted(root.glob("var/tmp/prata-build/runs/*/roots/*/var/db/pkg")):
        parts = target.relative_to(root).parts
        prefix = "/".join(parts[:parts.index("roots")])
        tree = target.parents[2].name
        installed = {p.parent.relative_to(target).as_posix() for p in target.glob("*/*/SLOT")}
        if installed:
            key = prefix, tree
            total = len(installed)
            vdb = len(compatible[key] & installed)
            signed = len(trusted[key] & installed)
            print(f"{target.parents[4].name}/{tree}: {vdb}/{total} com instância VDB compatível "
                  f"({vdb / total:.1%}), {signed}/{total} também com assinatura Gentoo verificada "
                  f"({signed / total:.1%})", flush=True)


def gpg_path(path, executable):
    path = Path(path).resolve()
    if os.name == "nt" and Path(executable).with_name("msys-2.0.dll").is_file():
        drive, relative = os.path.splitdrive(str(path).removeprefix("\\\\?\\"))
        return f"/{drive[0].lower()}/{relative.lstrip(chr(92)).replace(chr(92), '/')}"
    return str(path)


def audit_base(args):
    expected = PROJECT / "manifests/fase-04-kernels-sha256.txt"
    for line in expected.read_text(encoding="ascii").splitlines():
        digest, subpath = line.split()
        name = PurePosixPath(subpath).name
        recovered = list(args.root.rglob(name))
        verified = 0
        for path in recovered:
            with path.open("rb") as stream:
                verified += hashlib.file_digest(stream, "sha256").hexdigest() == digest
        print(f"{name}: {verified}/{len(recovered)} cópias conferem com o SHA-256 do Git", flush=True)
    for stage in sorted(args.root.rglob("stage3-amd64-*.tar.xz")):
        signature = stage.with_name(f"{stage.name}.asc")
        if not (signature.is_file() and args.keyring):
            print(f"{stage.name}: verificação da assinatura pendente", flush=True)
            continue
        result = subprocess.run(
            [args.gpgv, "--keyring", args.keyring, "--status-fd", "1",
             gpg_path(signature, args.gpgv), gpg_path(stage, args.gpgv)],
            capture_output=True, timeout=180, check=False,
        )
        valid = re.findall(rb"(?m)^\[GNUPG:\] VALIDSIG (.+)$", result.stdout)
        anchored = result.returncode == 0 and len(valid) == 1 and GENTOO_STAGE_SIGNER in valid[0].split()
        state = "assinatura Gentoo verificada" if anchored else "verificação da assinatura falhou"
        print(f"{stage.name}: {state}", flush=True)


def match_release_keygrips(args):
    # Match the archived names of private GnuPG files to a public identity only.
    pattern = re.compile(r"/private-keys-v1\.d/([0-9a-fA-F]{40})\.key$")
    revocation = re.compile(r"/release-signing/openpgp-revocs\.d/([0-9a-fA-F]{40})\.rev$")
    release_grips = set()
    portage_grips = set()
    release_revocations = set()
    with args.inventory.open(encoding="utf-8", errors="backslashreplace") as stream:
        for line in stream:
            line = line.rstrip("\r\n")
            if match := pattern.search(line):
                if "/release-signing/" in line:
                    release_grips.add(match[1].upper())
                if "/etc/portage/gnupg/" in line:
                    portage_grips.add(match[1].upper())
            if match := revocation.search(line):
                release_revocations.add(match[1].upper())
    with tempfile.TemporaryDirectory() as home:
        gpg = [args.gpg, "--no-options", "--batch", "--no-autostart", "--homedir", gpg_path(home, args.gpg),
               "--with-colons", "--with-keygrip"]
        checked = set()
        for ring in sorted(args.root.rglob("release.gpg")):
            declared = ring.with_name("release-key")
            if not declared.is_file():
                continue
            fingerprint = declared.read_text(encoding="ascii").strip().upper()
            if not re.fullmatch(r"[0-9A-F]{40}", fingerprint):
                continue
            public = subprocess.run(
                gpg + ["--show-keys", gpg_path(ring, args.gpg)],
                capture_output=True, text=True, timeout=30, check=False,
            )
            primary, role, matches = "", "", Counter()
            for record in public.stdout.splitlines():
                fields = record.split(":")
                if fields[0] in ("pub", "sub"):
                    role = fields[0]
                    if role == "pub":
                        primary = ""
                elif len(fields) > 9 and fields[0] == "fpr" and role == "pub":
                    primary = fields[9].upper()
                elif len(fields) > 9 and fields[0] == "grp" and primary == fingerprint:
                    if fields[9].upper() in release_grips:
                        matches[role] += 1
            identity = fingerprint, matches["pub"], matches["sub"]
            if public.returncode == 0 and identity not in checked:
                checked.add(identity)
                history = "confere com a referência Core 02.8" if fingerprint == PRATA_RELEASE_SIGNER else (
                    "difere da referência Core 02.8")
                if fingerprint in release_revocations:
                    history += ", referência de revogação no chaveiro arquivado"
                print(f"GnuPG da release {fingerprint} ({history}): {matches['pub']} chave primária e "
                      f"{matches['sub']} subchaves com keygrip correspondente no backup", flush=True)
        associated = set()
        for ring in sorted(args.root.rglob("pubring.kbx")):
            if "/etc/portage/gnupg/" not in ring.as_posix():
                continue
            public = subprocess.run(
                gpg + ["--no-default-keyring", "--keyring", gpg_path(ring, args.gpg), "--list-keys"],
                capture_output=True, text=True, timeout=30, check=False,
            )
            if public.returncode == 0:
                associated.update(re.findall(r"(?m)^grp:::::::::([A-F0-9]{40}):", public.stdout))
        print(f"Portage: {len(associated & portage_grips)}/{len(portage_grips)} keygrips distintos "
              "associados aos chaveiros públicos preservados", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, help="pasta artefatos gerada pela extração verificável")
    parser.add_argument("repo", type=Path, help="Git Gentoo com o snapshot fixado")
    parser.add_argument("--git", default="git")
    parser.add_argument("--gpgv", default="gpgv")
    parser.add_argument("--gpg", default="gpg")
    parser.add_argument("--inventory", type=Path, help="inventário original para cotejo local de keygrips")
    parser.add_argument("--keyring", help="keyring público com caminhos na sintaxe do GnuPG selecionado")
    parser.add_argument("--binhost-signer", action="append", default=[])
    args = parser.parse_args()
    if os.name == "nt" and not str(args.root).startswith("\\\\?\\"):
        args.root = Path("\\\\?\\" + str(args.root.resolve()))
    if not (args.root.parent / "EXTRACAO_VERIFICADA").is_file():
        raise SystemExit("Extração seletiva incompleta.")
    packages = sorted(args.root.rglob("*.gpkg.tar"))
    if not packages:
        raise SystemExit("A seleção não contém GPKGs.")
    audit_base(args)
    if args.inventory:
        match_release_keygrips(args)
    index = source_manifests(args.repo, args.git)
    overlay = PROJECT / "overlays/prata-desktop"
    for manifest in overlay.rglob("Manifest"):
        for name, size, hashes in manifest_rows(manifest.read_text(encoding="utf-8"), "DIST"):
            index[name].append((size, hashes))
    files = sorted(p for p in args.root.rglob("*") if p.is_file() and "distfiles" in p.relative_to(args.root).parts)
    with ThreadPoolExecutor(max_workers=4) as pool:
        dist = report(args.root.parent / "verificacao-distfiles.tsv", ("path", "bytes", "veredito"),
                      pool.map(lambda p: audit_distfile(p, args.root, index), files))
        print("Distfiles:", dict(dist), flush=True)
        packages_report = args.root.parent / "verificacao-gpkgs.tsv"
        gpkg = report(packages_report,
                      ("path", "CPV", "build_id", "arvore", "march", "ABI_X86",
                       "SHA256", "autenticidade", "compatibilidade", "modulos_NVIDIA"),
                      pool.map(lambda p: audit_package(p, args), packages))
        print("GPKGs:", dict(gpkg), flush=True)
    coverage(packages_report, args.root)


if __name__ == "__main__":
    main()
