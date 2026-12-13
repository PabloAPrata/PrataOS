#!/usr/bin/env python3
"""Configure rEFInd and its persistent UEFI entry on the installed ESP."""

from dataclasses import dataclass
import filecmp
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


ESP_GUID = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
REFIND_LOADER = r"\EFI\BOOT\BOOTX64.EFI"
WINDOWS_LOADER = r"\EFI\Microsoft\Boot\bootmgfw.efi"


def command(*args):
    return subprocess.run(args, check=True, capture_output=True, text=True, timeout=25).stdout


@dataclass(frozen=True)
class Entry:
    active: bool
    partuuid: str
    loader: str


@dataclass(frozen=True)
class Firmware:
    order: tuple
    next: str
    entries: dict

    @classmethod
    def read(cls):
        order = ()
        next_boot = ""
        entries = {}
        for line in command("efibootmgr", "--verbose").splitlines():
            if line.startswith("BootOrder:"):
                value = line.partition(":")[2].strip().upper()
                if value and not re.fullmatch(r"[0-9A-F]{4}(,[0-9A-F]{4})*", value):
                    raise ValueError("BootOrder UEFI inválido.")
                order = tuple(value.split(",")) if value else ()
            elif line.startswith("BootNext:"):
                next_boot = line.partition(":")[2].strip().upper()
            elif match := re.match(r"^Boot([0-9A-Fa-f]{4})(\*)?\s", line):
                path = re.search(r"HD\(\d+,GPT,([0-9a-f-]{36}),[^)]*\)/File\(([^)]*)\)", line, re.I)
                partuuid, loader = (part.lower() for part in path.groups()) if path else ("", "")
                entries[match[1].upper()] = Entry(bool(match[2]), partuuid, loader)
        return cls(order, next_boot, entries)

    def exact(self, partuuid, loader):
        return [number for number, entry in self.entries.items()
                if entry.partuuid == partuuid and entry.loader == loader.lower()]


def set_order(order):
    if order:
        command("efibootmgr", "--bootorder", ",".join(order))
    else:
        command("efibootmgr", "--delete-bootorder")


def configure_firmware(disk, partition_number, partuuid):
    before = Firmware.read()
    matches = before.exact(partuuid, REFIND_LOADER)
    if len(matches) > 1:
        raise ValueError("Há entradas UEFI PrataOS duplicadas para a ESP selecionada.")
    target = matches[0] if matches else None
    if before.next and before.next != target:
        raise ValueError("Há outra inicialização única agendada no firmware. Use-a antes de instalar.")
    creation_attempted = target is None
    created = None
    activated = False
    order_written = False
    try:
        if target is None:
            command("efibootmgr", "--create-only", "--disk", disk, "--part", str(partition_number),
                    "--label", "PrataOS (rEFInd)", "--loader", REFIND_LOADER)
            after_create = Firmware.read()
            new = set(after_create.exact(partuuid, REFIND_LOADER)) - before.entries.keys()
            if len(new) != 1:
                raise ValueError("O firmware não confirmou a nova entrada PrataOS.")
            created = target = new.pop()
            if after_create.order != before.order:
                order_written = True
                raise ValueError("O firmware alterou a ordem antes da confirmação.")
            active = after_create.entries[target].active
        else:
            active = before.entries[target].active
        if not active:
            activated = True
            command("efibootmgr", "--bootnum", target, "--active")
        order = (target,) + tuple(number for number in before.order if number != target)
        if order != before.order:
            order_written = True
            set_order(order)
        verified = Firmware.read()
        if (verified.order != order or verified.next != before.next
                or verified.entries.get(target) != Entry(True, partuuid, REFIND_LOADER.lower())
                or any(verified.entries.get(number) != entry for number, entry in before.entries.items()
                       if number != target)):
            raise ValueError("A leitura da UEFI não confirmou o rEFInd e as entradas anteriores.")
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        recovery_errors = []
        if creation_attempted and not created:
            try:
                partial = Firmware.read()
                candidates = set(partial.exact(partuuid, REFIND_LOADER)) - before.entries.keys()
                if len(candidates) == 1:
                    created = candidates.pop()
                    order_written = partial.order != before.order
            except (OSError, ValueError, subprocess.SubprocessError) as recovery_error:
                recovery_errors.append(str(recovery_error))
        for undo in (
            lambda: set_order(before.order) if order_written else None,
            lambda: command("efibootmgr", "--bootnum", created, "--delete-bootnum") if created else None,
            lambda: command("efibootmgr", "--bootnum", target, "--inactive") if activated and not created else None,
        ):
            try:
                undo()
            except (OSError, subprocess.SubprocessError) as recovery_error:
                recovery_errors.append(str(recovery_error))
        try:
            if Firmware.read() != before:
                recovery_errors.append("O estado UEFI difere do inventário anterior.")
        except (OSError, ValueError, subprocess.SubprocessError) as recovery_error:
            recovery_errors.append(str(recovery_error))
        if recovery_errors:
            raise ValueError("A atualização UEFI falhou e a restauração precisa ser conferida no Recovery.") from error
        raise


def find_windows(partitions, own_uuid):
    found = []
    for part in partitions:
        part_uuid = (part.get("partuuid") or "").lower()
        if part_uuid == own_uuid or (part.get("parttype") or "").lower() != ESP_GUID:
            continue
        if not re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", part_uuid):
            continue
        if part.get("fstype") != "vfat":
            continue
        with tempfile.TemporaryDirectory(prefix="prata-windows-esp-") as directory:
            command("mount", "--types", "vfat", "--options", "ro,nodev,noexec,nosuid",
                    "--", part["path"], directory)
            try:
                if (Path(directory) / "EFI/Microsoft/Boot/bootmgfw.efi").is_file():
                    found.append(part_uuid)
            finally:
                command("umount", "--", directory)
    found = sorted(set(found))
    if len(found) > 1:
        firmware = Firmware.read()
        for number in firmware.order:
            entry = firmware.entries.get(number)
            if entry and entry.active and entry.loader == WINDOWS_LOADER.lower() and entry.partuuid in found:
                return entry.partuuid
        raise ValueError("Há várias ESPs do Windows e a UEFI não identifica uma entrada principal.")
    return found[0] if found else None


def configure_menu(esp, system, windows):
    config = esp / "EFI/BOOT/refind.conf"
    if windows:
        contents = command("awk", "-v", f"partuuid={windows}", "-f",
                           str(system / "refind-windows.awk"), str(config))
    else:
        contents = config.read_text(encoding="utf-8")
    default = "Windows Boot Manager" if windows else "PrataOS K3"
    contents, count = re.subn(r"(?m)^default_selection[^\n]*$", f'default_selection "{default}"', contents)
    if count != 1:
        raise ValueError("A configuração rEFInd não tem uma opção padrão única.")
    fd, temp = tempfile.mkstemp(prefix="refind.", dir=config.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as staged:
            staged.write(contents)
            staged.flush()
            os.fsync(staged.fileno())
        os.replace(temp, config)
        command("sync", "-f", str(esp))
    finally:
        Path(temp).unlink(missing_ok=True)


def partitions_on_host():
    return json.loads(command("lsblk", "--json", "--list", "--paths", "--output",
                              "PATH,PARTUUID,PARTTYPE,FSTYPE,PKNAME,PARTN"))["blockdevices"]


def configure(root):
    esp = root / "boot/efi"
    system = root / "usr/share/prata/secure-boot"
    if not system.is_dir():
        return  # Historical unsigned media use the legacy GRUB job.
    mount = json.loads(command("findmnt", "--json", "--mountpoint", str(esp),
                               "--output", "SOURCE,FSTYPE"))["filesystems"]
    if len(mount) != 1 or mount[0]["fstype"] != "vfat":
        raise ValueError("A ESP PrataOS não está montada em FAT32.")
    device = mount[0]["source"]
    partitions = partitions_on_host()
    matches = [part for part in partitions if part["path"] == device]
    if len(matches) != 1 or (matches[0]["parttype"] or "").lower() != ESP_GUID:
        raise ValueError("Não foi possível identificar a ESP PrataOS.")
    own = matches[0]
    for original, installed in (("refind.efi", "EFI/BOOT/BOOTX64.EFI"), ("k3.efi", "EFI/PrataOS/k3.efi"),
                                ("k0.efi", "EFI/PrataOS/k0.efi")):
        if not filecmp.cmp(system / original, esp / installed, shallow=False):
            raise ValueError("Os binários EFI copiados divergem do payload autenticado.")
    partuuid = (own["partuuid"] or "").lower()
    if not partuuid or not own["partn"] or not own["pkname"]:
        raise ValueError("A ESP precisa ter PARTUUID, número de partição e disco pai.")
    parent = str(Path("/dev", own["pkname"])) if not own["pkname"].startswith("/") else own["pkname"]
    windows = find_windows(partitions, partuuid)
    configure_menu(esp, system, windows)
    command("sync", "-f", str(root))
    configure_firmware(parent, own["partn"], partuuid)


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--probe"]:
            if Firmware.read().next:
                raise ValueError("Outra inicialização única está agendada no firmware.")
            find_windows(partitions_on_host(), "")
        elif len(sys.argv) == 2 and re.fullmatch(r"/tmp/calamares-root-[A-Za-z0-9_-]+", sys.argv[1]):
            configure(Path(sys.argv[1]))
        else:
            raise ValueError("Raiz do Calamares inválida.")
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
