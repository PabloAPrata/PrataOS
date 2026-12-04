#!/usr/bin/env bash
set -euo pipefail
trap 'printf "Falha na verificação de bibliotecas, linha %s\n" "$LINENO" >&2' ERR

root=${1:?Informe o rootfs}
version=595.112.07
chroot "$root" portageq has_version / "=x11-drivers/nvidia-drivers-$version-r2"
[[ $(chroot "$root" portageq envvar VIDEO_CARDS) == nvidia ]]
for abi in lib lib64; do
    elf_class=ELF32
    if [[ $abi == lib64 ]]; then elf_class=ELF64; fi
    for library in libEGL_nvidia libGLX_nvidia libnvidia-glcore libnvidia-ml libcuda; do
        soname=/usr/$abi/$library.so.$version
        [[ $(LC_ALL=C readelf -h "$root$soname" | awk '$1 == "Class:" { print $2 }') == "$elf_class" ]]
        links=$(chroot "$root" env LC_ALL=C ldd "$soname")
        [[ $links != *"not found"* ]]
        printf 'userspace=%s %s\n' "$elf_class" "$soname"
    done
    for library in libEGL_nvidia libGLX_nvidia; do
        [[ $(chroot "$root" readlink -f "/usr/$abi/$library.so.0") == "/usr/$abi/$library.so.$version" ]]
    done
done
for library in libnvidia-encode libnvcuvid; do
    [[ -s $root/usr/lib64/$library.so.$version ]]
done
[[ -x $root/usr/bin/nvidia-smi ]]
python3 - "$root" <<'PY'
import bz2
import gzip
import json
import lzma
import subprocess
import sys
from pathlib import Path

root = Path(sys.argv[1])
for descriptor, library in (
    ("usr/share/vulkan/icd.d/nvidia_icd.json", "libGLX_nvidia.so.0"),
    ("usr/share/glvnd/egl_vendor.d/10_nvidia.json", "libEGL_nvidia.so.0"),
):
    data = json.loads((root / descriptor).read_text())
    assert data["ICD"]["library_path"] == library, descriptor
    print(f"{descriptor} -> {library}")

document = next((root / "usr/share/doc/nvidia-drivers-595.112.07-r2").glob("supported-gpus.json*"))
decompressors = {".bz2": bz2.decompress, ".gz": gzip.decompress, ".xz": lzma.decompress}
if document.suffix == ".zst":
    data = subprocess.check_output(["zstd", "-qdc", "--", str(document)])
else:
    data = document.read_bytes()
    if document.suffix in decompressors:
        data = decompressors[document.suffix](data)
cards = json.loads(data)["chips"]
assert any(
    chip["devid"].lower() == "0x2d04"
    and chip["name"] == "NVIDIA GeForce RTX 5060 Ti"
    and "kernelopen" in chip.get("features", [])
    for chip in cards
)
print("RTX 5060 Ti 10de:2d04 com kernelopen no catálogo oficial do pacote")
PY
