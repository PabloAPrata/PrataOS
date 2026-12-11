#!/usr/bin/env python3
"""Check file bytes and hardlink relationships after rsync's metadata check."""
from pathlib import Path
import os
import stat
import sys


def same_contents(reference, actual):
    with reference.open("rb") as source, actual.open("rb") as copy:
        while True:
            chunk = source.read(1024 * 1024)
            if copy.read(len(chunk)) != chunk:
                return False
            if not chunk:
                return not copy.read(1)


def difference(reference, actual):
    forward, reverse = {}, {}
    checked = set()
    for folder, dirs, files in os.walk(reference, followlinks=False, onerror=raise_walk_error):
        for name in dirs + files:
            source = Path(folder, name)
            path = source.relative_to(reference)
            copy = actual / path
            source_stat, copy_stat = source.lstat(), copy.lstat()
            kind = stat.S_IFMT(source_stat.st_mode)
            if kind != stat.S_IFMT(copy_stat.st_mode):
                return f"Tipo de arquivo divergente: {str(path)!r}"
            if not stat.S_ISDIR(kind) and (source_stat.st_nlink > 1 or copy_stat.st_nlink > 1):
                left = source_stat.st_dev, source_stat.st_ino
                right = copy_stat.st_dev, copy_stat.st_ino
                if forward.setdefault(left, right) != right or reverse.setdefault(right, left) != left:
                    return f"Hardlink divergente: {str(path)!r}"
                if (left, right) in checked:
                    continue
                checked.add((left, right))
            if stat.S_ISREG(kind) and not same_contents(source, copy):
                return f"Conteúdo divergente: {str(path)!r}"
    return None


def raise_walk_error(error):
    raise error


if __name__ == "__main__":
    expected, copied = map(Path, sys.argv[1:])
    if mismatch := difference(expected, copied):
        print(mismatch)
        sys.exit(42)
