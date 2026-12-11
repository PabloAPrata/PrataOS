"""Select authenticated, installed binary instances for a seed bundle."""

from collections import Counter
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys

import portage
from portage.gpkg import gpkg


def digest(path):
    with path.open("rb") as handle:
        return hashlib.file_digest(handle, "sha256").hexdigest()


def fields(value):
    return tuple(sorted(set(value.split())))


def installed(root):
    return {str(slot.parent.relative_to(root)): slot.parent for slot in root.glob("*/*/SLOT")}


def value(path, key):
    item = path / key
    return item.read_bytes().strip() if item.is_file() else b""


def metadata_matches(data, package):
    for key in ("SLOT", "repository", "BUILD_ID", "BUILD_TIME", "CHOST", "CFLAGS", "CXXFLAGS"):
        original = value(package, key)
        if original and original != data.get(key, b"").strip():
            return key
    for key in ("USE", "ABI_X86"):
        original = value(package, key)
        if (original or key == "USE") and fields(original) != fields(data.get(key, b"")):
            return key
    return None


def select(run, candidate, destination, snapshot, settings, tree):
    source = run / "roots" / tree
    output = destination / tree
    all_installed = installed(source / "var/db/pkg")
    local = candidate / "binpkgs" if tree == "target" else run / "package-cache" / tree / "binpkgs"
    roots = {"local": local}
    if tree != "target":
        roots["gentoo"] = run / "package-cache" / tree / "binhost" / "gentoo"
    selected = set()
    reasons = Counter()
    output.mkdir(mode=0o700)
    (output / "build.txt").write_bytes(
        f"snapshot={snapshot}\ntree={tree}\nsource_run={run.name}\n".encode()
        + (source / "etc/portage/make.conf").read_bytes()
    )

    with (output / "inventory.tsv").open("w") as report:
        columns = ("origem", "arquivo", "CPV", "build_id", "resultado")
        print(*columns, sep="\t", file=report)
        for kind, cache in roots.items():
            if not cache.is_dir():
                reasons[f"{kind}:cache-ausente"] += 1
                continue
            candidates = cache.rglob("*.gpkg.tar")
            for original in sorted(candidates):
                if not original.is_file() or original.is_symlink() or not original.resolve().is_relative_to(cache):
                    reasons[f"{kind}:caminho-inválido"] += 1
                    print(kind, original.relative_to(cache), "", "", "caminho inválido", sep="\t", file=report)
                    continue
                rel = original.relative_to(cache)
                cpv = build_id = ""
                try:
                    package = gpkg(settings, gpkg_file=str(original),
                                   verify_signature=True if kind == "gentoo" else None)
                    if kind == "gentoo" and not (package.request_signature and package.verify_signature):
                        raise RuntimeError("Portage não está exigindo assinatura Gentoo")
                    data = package.get_metadata()
                    category = data.get("CATEGORY", b"").decode().strip()
                    pf = data.get("PF", b"").decode().strip()
                    if not category or not pf:
                        raise ValueError("GPKG sem CATEGORY ou PF")
                    cpv = f"{category}/{pf}"
                    build_id = data.get("BUILD_ID", b"").decode().strip()
                    if cpv not in all_installed:
                        decision = "CPV não instalado"
                    elif not (value(all_installed[cpv], "BUILD_TIME") or value(all_installed[cpv], "BINPKGMD5")):
                        decision = "VDB sem identidade da instância"
                    elif mismatch := metadata_matches(data, all_installed[cpv]):
                        decision = f"metadados divergentes: {mismatch}"
                    elif (recorded := value(all_installed[cpv], "BINPKGMD5")) and recorded != md5(original):
                        decision = "metadados divergentes: BINPKGMD5"
                    else:
                        # Match metadata before performing the full image verification.
                        package._verify_binpkg()
                        copied = output / "binpkgs" / rel
                        copied.parent.mkdir(parents=True, exist_ok=True)
                        expected = digest(original)
                        if copied.exists():
                            decision = "duplicado" if digest(copied) == expected else "colisão"
                        else:
                            subprocess.run(["cp", "--reflink=auto", "--", original, copied], check=True)
                            if expected != digest(copied):
                                copied.unlink()
                                raise ValueError("cópia divergente")
                            decision = "selecionado"
                            selected.add(cpv)
                except (portage.exception.PortageException, ValueError, OSError) as exc:
                    decision = f"rejeitado: {type(exc).__name__}"
                reasons[f"{kind}:{decision}"] += 1
                print(kind, rel, cpv, build_id, decision, sep="\t", file=report)
    (output / "sem-binario.txt").write_text("".join(f"{cpv}\n" for cpv in sorted(all_installed.keys() - selected)))
    files = (output / "binpkgs").rglob("*.gpkg.tar")
    inventory = [output / name for name in ("build.txt", "inventory.tsv", "sem-binario.txt")]
    index = (roots.get("gentoo") or roots["local"]) / "Packages"
    if index.is_file():
        saved = output / "origin-Packages"
        shutil.copyfile(index, saved)
        inventory.append(saved)
    with (output / "SHA256SUMS").open("w") as manifest:
        for path in sorted([*inventory, *files]):
            print(f"{digest(path)}  ./{path.relative_to(output)}", file=manifest)
    print(f"{tree}: {len(selected)}/{len(all_installed)} CPVs com ao menos uma cópia selecionada")
    for reason, count in sorted(reasons.items()):
        print(f"  {count} {reason}")
    return bool(selected)


def md5(path):
    # Portage recorded this identifier. Signed SHA-256 authenticates the bundle.
    with path.open("rb") as handle:
        return hashlib.file_digest(handle, "md5").hexdigest().encode()


def main():
    run, candidate, dest, snapshot, trust = sys.argv[1:]
    settings = portage.config(clone=portage.settings)
    settings.unlock()
    settings["BINPKG_GPG_VERIFY_GPG_HOME"] = trust
    settings.features.discard("binpkg-ignore-signature")
    # GPG home only contains public Gentoo trust material.
    trees = ("target", "live", "recovery")
    results = [select(Path(run), Path(candidate), Path(dest), snapshot, settings, tree) for tree in trees]
    return 0 if all(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
