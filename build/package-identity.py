"""Emit a stable TSV of installed instances and effective compiler metadata."""

import csv
from pathlib import Path
import re
import sys

FIELDS = (
    "SLOT", "USE", "ABI_X86", "BUILD_ID", "BUILD_TIME", "repository",
    "CHOST", "CFLAGS", "CXXFLAGS", "FFLAGS", "FCFLAGS", "RUSTFLAGS",
)


def attributes(package):
    environment = package / "environment.bz2"
    declarations = {}
    if environment.is_file():
        import bz2

        with bz2.open(environment, "rt", encoding="utf-8", errors="surrogateescape") as stream:
            for line in stream:
                match = re.fullmatch(r"(?:declare -[a-zA-Z]+ )?(\w+)=(.*)\n?", line)
                if match and match[1] in FIELDS:
                    declarations[match[1]] = match[2].strip()
    for key in FIELDS:
        path = package / key
        value = path.read_text(errors="surrogateescape").strip() if path.is_file() else declarations.get(key, "")
        yield " ".join(sorted(set(value.split()))) if key in ("USE", "ABI_X86") else value


def main(root):
    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(("CPV", *FIELDS))
    packages = sorted(root.glob("*/*/SLOT"))
    if not packages:
        raise SystemExit("Inventário instalado vazio.")
    for slot in packages:
        writer.writerow((slot.parent.relative_to(root).as_posix(), *attributes(slot.parent)))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
