#!/usr/bin/env python3
"""Revalidate the native Calamares plan without modifying storage."""

import json
from pathlib import Path
import subprocess
import sys


EFI = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
BASIC_DATA = "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7"
MICROSOFT_RESERVED = "e3c9e316-0b5c-4db8-817d-f92df00215ae"
WINDOWS_RECOVERY = "de94bba4-06d1-4d40-a16a-bfd50179d6ac"


def command(*args):
    result = subprocess.run(args, capture_output=True, text=True, timeout=45)
    if result.returncode:
        raise ValueError(result.stderr.strip() or f"Falha ao verificar {args[0]}.")
    return result.stdout


def require_install_mode():
    if not Path("/sys/firmware/efi").is_dir():
        raise ValueError("Inicie a mídia em modo UEFI.")
    secure_install = Path("/usr/share/prata/secure-install").exists()
    if not secure_install and not Path("/usr/share/prata/verity-install").exists():
        return
    if secure_install:
        variables = Path("/sys/firmware/efi/efivars")
        guid = "8be4df61-93ca-11d2-aa0d-00e098032b8c"
        for name, value in (("SecureBoot", 1), ("SetupMode", 0)):
            raw = (variables / f"{name}-{guid}").read_bytes()
            if len(raw) != 5 or raw[4] != value:
                raise ValueError("Secure Boot deve estar ativo e Setup Mode desativado.")
    mapper = command("dmsetup", "status", "prata-verified").split()
    if len(mapper) != 4 or mapper[2:] != ["verity", "V"]:
        raise ValueError("A mídia Live precisa estar protegida por dm-verity.")
    if secure_install:
        command("/usr/bin/unshare", "--mount", "--propagation", "private", "/usr/bin/python3", "-I",
                "/usr/libexec/prata-configure-installed-boot", "--probe")


def current_disk(device):
    disks = json.loads(command("lsblk", "--json", "--tree", "--bytes", "--paths",
                               "--output", "PATH,TYPE,RO,PTTYPE,PARTTYPE,PARTUUID,FSTYPE,MOUNTPOINTS",
                               "--", device))["blockdevices"]
    if len(disks) != 1 or disks[0]["path"] != device or disks[0]["type"] != "disk":
        raise ValueError("O destino não corresponde mais ao disco selecionado.")
    disk = disks[0]
    children = disk.get("children", [])
    if disk["ro"] or any(disk.get("mountpoints") or []):
        raise ValueError("O disco de destino está em uso ou é somente leitura.")
    for item in children:
        holders = Path("/sys/class/block", Path(item["path"]).name, "holders")
        if (item["type"] != "part" or item.get("children") or any(item.get("mountpoints") or [])
                or not holders.is_dir() or any(holders.iterdir())):
            raise ValueError("O disco contém uma partição montada ou em uso.")
    return disk, children


def validate_gpt(device, children, original):
    with open(device, "rb") as disk:
        entries = disk.read(512)[446:512]
    if len(entries) != 66 or entries[64:] != b"\x55\xaa":
        raise ValueError("A GPT do destino não tem um MBR de proteção válido.")
    types = [entries[index] for index in (4, 20, 36, 52)]
    if sorted(types) != [0, 0, 0, 0xEE]:
        raise ValueError("O particionador não aceita GPT híbrida.")
    command("sfdisk", "--verify", "--", device)
    table = json.loads(command("sfdisk", "--json", "--", device))["partitiontable"]
    observed = {p["node"]: (p["start"], p["start"] + p["size"] - 1, p["uuid"].lower(), p["type"].lower())
                for p in table.get("partitions", [])}
    if observed != original or len(observed) != len(children):
        raise ValueError("A tabela de partições mudou desde a seleção. Revise o plano novamente.")


def validate(plan):
    path = plan["disk"]
    sequence = Path("/sys/class/block", Path(path).name, "diskseq").read_text().strip()
    if not sequence or sequence != plan["diskseq"]:
        raise ValueError("O disco foi removido ou substituído depois da seleção.")
    disk, children = current_disk(path)
    original = {p["path"]: (int(p["first"]), int(p["last"]), p["uuid"].strip("{}").lower(),
                            p["type"].strip("{}").lower()) for p in plan["original"]}
    if disk["pttype"] == "gpt":
        validate_gpt(path, children, original)
    elif disk["pttype"] or original or children or not plan["reset"]:
        raise ValueError("Selecione um disco GPT ou um disco vazio para criar uma GPT.")
    else:
        signatures = command("wipefs", "--no-act", "--noheadings", "--output", "TYPE", "--", path)
        if signatures.strip():
            raise ValueError("O disco aparenta estar vazio, mas contém assinaturas de armazenamento.")

    edited = {}
    for operation in plan["edits"]:
        part = operation["path"]
        edited[part] = edited.get(part, False) or operation["resize"]
    for item in children:
        if not plan["reset"] and item["path"] not in edited:
            continue
        kind = (item["parttype"] or "").lower()
        fs = (item["fstype"] or "").lower()
        if kind in {EFI, BASIC_DATA, MICROSOFT_RESERVED, WINDOWS_RECOVERY} or fs in {
                "ntfs", "exfat", "bitlocker", "iso9660", "crypto_luks", "lvm2_member", "linux_raid_member"}:
            raise ValueError("O plano modifica uma partição protegida. Use uma área livre ou outro disco.")
        if edited.get(item["path"]) and fs not in {"ext4", "btrfs"}:
            raise ValueError("Redimensionamento disponível somente para ext4 e Btrfs desmontados.")


if __name__ == "__main__":
    try:
        require_install_mode()
        validate(json.load(sys.stdin))
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
