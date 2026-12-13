"""Verify that a disposable Windows virtual-disk overlay preserved its partitions."""
import argparse
import json
from pathlib import Path
import stat
import struct
import subprocess
from tempfile import TemporaryDirectory
from uuid import UUID
from zlib import crc32

SECTOR = 512
ESP = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
PRATA_ROOT = "4f68bce3-e8cd-4db1-96e7-fbcaf984b709"
EXPECTED = {
    ESP,
    "e3c9e316-0b5c-4db8-817d-f92df00215ae",
    "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7",
    "de94bba4-06d1-4d40-a16a-bfd50179d6ac",
}


def call(binary, *args):
    return subprocess.check_output((str(binary), *map(str, args)))


def read_at(binary, disk, first, count, directory):
    path = directory / "virtual-sectors.bin"
    # qemu-img dd applies count to the input before applying skip.
    call(binary, "dd", "bs=512", f"skip={first}", f"count={first + count}", f"if={disk}", f"of={path}")
    data = path.read_bytes()
    if len(data) != count * SECTOR:
        raise ValueError("Leitura incompleta da imagem virtual.")
    return data


def gpt_header(binary, image, lba, capacity, directory):
    sector = read_at(binary, image, lba, 1, directory)
    signature, _, length, checksum = struct.unpack_from("<8sIII", sector)
    recorded = bytearray(sector[:length])
    recorded[16:20] = bytes(4)
    if signature != b"EFI PART" or not 92 <= length <= SECTOR or crc32(recorded) != checksum:
        raise ValueError("Cabeçalho GPT inválido.")
    current, backup, first, last, disk, table, count, width, checksum = struct.unpack_from("<QQQQ16sQIII", sector, 24)
    final = capacity // SECTOR - 1
    if not (current == lba and {current, backup} == {1, final}
            and 2 <= first <= last < final and 4 <= count <= 128 and width == 128):
        raise ValueError("Geometria GPT inesperada para a referência Windows.")
    size = count * width
    sectors = (size + SECTOR - 1) // SECTOR
    if not (2 <= table <= first - sectors if lba == 1 else last < table <= final - sectors):
        raise ValueError("A tabela de partições GPT está fora do espaço reservado.")
    data = read_at(binary, image, table, sectors, directory)[:size]
    if crc32(data) != checksum:
        raise ValueError("A CRC da tabela GPT é inválida.")
    return (UUID(bytes_le=disk), first, last), data


def gpt(binary, image, capacity, directory):
    metadata, data = gpt_header(binary, image, 1, capacity, directory)
    if gpt_header(binary, image, capacity // SECTOR - 1, capacity, directory) != (metadata, data):
        raise ValueError("A GPT primária diverge da cópia de segurança.")
    _, first, last = metadata
    entries = {}
    for offset in range(0, len(data), 128):
        entry = data[offset:offset + 128]
        if any(entry[:16]):
            kind, unique, start, end, _ = struct.unpack_from("<16s16sQQQ", entry)
            partition = str(UUID(bytes_le=unique))
            if partition in entries or not first <= start <= end <= last:
                raise ValueError("Entrada de partição inválida.")
            entries[partition] = (str(UUID(bytes_le=kind)), start, end, entry)
    ordered = sorted(entries.values(), key=lambda entry: entry[1])
    if any(left[2] >= right[1] for left, right in zip(ordered, ordered[1:])):
        raise ValueError("A tabela contém partições sobrepostas.")
    return metadata, entries


def changed_ranges(binary, overlay, capacity):
    end = 0
    for extent in json.loads(call(binary, "map", "--output=json", overlay)):
        start, length = extent["start"], extent["length"]
        if start != end or length <= 0 or start % SECTOR or length % SECTOR:
            raise ValueError("O mapa do disco virtual é descontínuo ou desalinhado.")
        end = start + length
        if extent["depth"] == 0 and extent["present"]:
            yield start, end
    if end != capacity:
        raise ValueError("O mapa não cobre o disco virtual inteiro.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("qemu_img", type=Path)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("overlay", type=Path)
    parser.add_argument("scenario", choices=("pristine", "shared"))
    args = parser.parse_args()
    if any(not stat.S_ISREG(path.lstat().st_mode) for path in (args.baseline, args.overlay)):
        raise ValueError("A prova usa somente imagens virtuais regulares.")
    baseline = args.baseline.resolve()
    overlay = args.overlay.resolve()
    chain = json.loads(call(args.qemu_img, "info", "--backing-chain", "--output=json", overlay))
    if len(chain) != 2 or Path(chain[1]["filename"]).resolve() != baseline:
        raise ValueError("A imagem de teste não deriva diretamente da referência verificada.")
    capacity = chain[1]["virtual-size"]
    if chain[0]["virtual-size"] != capacity:
        raise ValueError("A imagem virtual mudou de tamanho.")
    with TemporaryDirectory(dir=overlay.parent) as scratch:
        location = Path(scratch)
        table, original = gpt(args.qemu_img, baseline, capacity, location)
        after, current = gpt(args.qemu_img, overlay, capacity, location)
        if not EXPECTED <= {entry[0] for entry in original.values()}:
            raise ValueError("A referência não tem ESP, MSR, dados e Recovery Windows.")
        if table != after or any(current.get(partition) != entry for partition, entry in original.items()):
            raise ValueError("A instalação alterou uma entrada da GPT do Windows.")
        added = [current[identifier] for identifier in current.keys() - original.keys()]
        expected = [ESP, PRATA_ROOT] if args.scenario == "shared" else []
        if sorted(entry[0] for entry in added) != sorted(expected):
            raise ValueError("As novas partições não correspondem ao cenário.")
        for kind, first, last, _ in added:
            if kind == ESP:
                sector = read_at(args.qemu_img, overlay, first, 1, location)
                if sector[82:90] != b"FAT32   ":
                    raise ValueError("A ESP nova não tem o cabeçalho FAT32 esperado.")
            else:
                if last < first + 128:
                    raise ValueError("A raiz PrataOS é curta demais para um superbloco Btrfs.")
                superblock = read_at(args.qemu_img, overlay, first + 128, 1, location)
                if superblock[64:72] != b"_BHRfS_M":
                    raise ValueError("A raiz PrataOS não tem o superbloco Btrfs esperado.")
        changes = list(changed_ranges(args.qemu_img, overlay, capacity))
        for _, first, last, _ in original.values():
            for first_byte, end_byte in changes:
                start = max(first * SECTOR, first_byte)
                end = min((last + 1) * SECTOR, end_byte)
                for chunk in range(start, end, 4 * 1024 * 1024):
                    count = min(4 * 1024 * 1024, end - chunk) // SECTOR
                    if read_at(args.qemu_img, baseline, chunk // SECTOR, count, location) != read_at(
                            args.qemu_img, overlay, chunk // SECTOR, count, location):
                        raise ValueError("A instalação alterou dados de uma partição Windows.")
    print("PRATA_QA_GPT_E_PARTICOES_WINDOWS_PRESERVADAS", args.scenario, len(original))


if __name__ == "__main__":
    main()
