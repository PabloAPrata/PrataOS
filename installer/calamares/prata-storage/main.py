import fcntl
import json
from pathlib import Path
import subprocess
import uuid


PAYLOAD = Path("/opt/prataos/payload")
ESP_TYPE = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
LINUX_TYPE = "0fc63daf-8483-4772-8e79-3d69d8477de4"
SECURE_LINUX_TYPE = "4f68bce3-e8cd-4db1-96e7-fbcaf984b709"
SECURE_INSTALL = Path("/usr/share/prata/secure-install")
EFI_GLOBAL = "8be4df61-93ca-11d2-aa0d-00e098032b8c"


def root_type():
    return SECURE_LINUX_TYPE if SECURE_INSTALL.exists() else LINUX_TYPE


def require_secure_boot():
    variables = Path("/sys/firmware/efi/efivars")
    for variable, expected in (("SecureBoot", 1), ("SetupMode", 0)):
        if (variables / f"{variable}-{EFI_GLOBAL}").read_bytes()[4:] != bytes([expected]):
            raise ValueError("Inicie a mídia assinada com Secure Boot ativo e fora de Setup Mode.")


COLUMNS = "PATH,TYPE,SIZE,RO,MAJ:MIN,MODEL,SERIAL,WWN,MOUNTPOINTS,PTTYPE,PARTTYPE,PARTUUID"


def command(*args, **kwargs):
    return subprocess.run(args, check=True, text=True, capture_output=True, **kwargs).stdout


def dialog(*args):
    return command("zenity", *args).strip()


def device(identifier, directory, expected_type):
    if not identifier or "/" in identifier or identifier in {".", ".."}:
        raise ValueError("Indique somente o identificador, sem o diretório.")
    link = Path(directory) / identifier
    if not link.is_symlink():
        raise ValueError(f"Identificador ausente: {link}")
    resolved = str(link.resolve(strict=True))
    result = json.loads(command("lsblk", "-bJ", "--tree", "-o", COLUMNS, resolved))["blockdevices"]
    if len(result) != 1 or result[0]["type"] != expected_type or result[0]["ro"]:
        raise ValueError(f"Dispositivo incompatível: {link}")
    return result[0]


def available(node):
    if any(node.get("mountpoints") or ()) or node["type"] not in {"disk", "part"}:
        raise ValueError(f"Dispositivo em uso: {node['path']}")
    for child in node.get("children", []):
        available(child)


def signature_free(node):
    result = json.loads(command("wipefs", "--no-act", "--json", node["path"]))
    if result["signatures"]:
        raise ValueError(f"Assinatura de partição ou filesystem presente: {node['path']}")


def check_target(disk_id, part_ids):
    disk = device(disk_id, "/dev/disk/by-id", "disk")
    available(disk)
    sequence = Path("/sys/dev/block") / disk["maj:min"] / "diskseq"
    disk["diskseq"] = sequence.read_text().strip()
    if disk["size"] < 30 * 1024**3:
        raise ValueError("O destino precisa de pelo menos 30 GiB.")
    if not part_ids:
        signature_free(disk)
        if disk.get("children") or disk["pttype"]:
            raise ValueError("O modo disco vazio requer um disco sem tabela e sem partições.")
        return disk, []
    if disk["pttype"] != "gpt":
        raise ValueError("O modo preparado requer GPT.")
    partitions = [device(part, "/dev/disk/by-partuuid", "part") for part in part_ids]
    direct = {child["path"] for child in disk.get("children", [])}
    secure = SECURE_INSTALL.exists()
    minimum_esp = (1024 if secure else 512) * 1024**2
    if secure and any((child.get("parttype") or "").lower() == SECURE_LINUX_TYPE
                      and child["path"] != partitions[1]["path"]
                      for child in disk.get("children", [])):
        raise ValueError("O disco tem outra partição GPT root x86-64.")
    for node, expected, minimum in zip(partitions, (ESP_TYPE, root_type()), (minimum_esp, 28 * 1024**3)):
        if node["path"] not in direct or node["parttype"].lower() != expected or node["size"] < minimum:
            raise ValueError(f"Partição fora do disco, tipo ou capacidade exigida: {node['path']}")
        signature_free(node)
    return disk, partitions


def verify_payload():
    command("/usr/libexec/prata-verify-payload", str(PAYLOAD))


def apply_storage():
    if not Path("/sys/firmware/efi").is_dir():
        raise ValueError("Inicie a Live em UEFI para instalar.")
    if SECURE_INSTALL.exists():
        require_secure_boot()
    mode = dialog("--list", "--title=Destino PrataOS", "--column=Modo",
                  "Disco vazio", "Partições preparadas")
    if mode not in {"Disco vazio", "Partições preparadas"}:
        raise ValueError("Escolha um modo de instalação.")
    disk_id = dialog("--entry", "--text=Identificador do disco listado em /dev/disk/by-id")
    part_ids = []
    if mode == "Partições preparadas":
        part_ids = [
            dialog("--entry", "--text=PARTUUID da ESP dedicada, vazia e sem filesystem"),
            dialog("--entry", "--text=PARTUUID da partição Linux vazia e sem filesystem"),
        ]
    disk, partitions = check_target(disk_id, part_ids)
    affected = ", ".join(p["path"] for p in partitions) or "nova GPT, ESP de 1 GiB e Btrfs no restante"
    confirmation = dialog(
        "--entry", "--title=Confirmar gravação",
        f"--text={disk['path']} | {disk['model']} | {disk['size']} bytes\n"
        f"Operações: {affected}\nDigite o identificador do disco para confirmar.",
    )
    if confirmation != disk_id:
        raise ValueError("A confirmação deve reproduzir o identificador do disco.")
    verify_payload()
    if (disk, partitions) != check_target(disk_id, part_ids):
        raise ValueError("O destino mudou após a confirmação.")
    print(f"PrataOS: destino confirmado {disk_id}, {disk['maj:min']}, {disk['size']} bytes; {affected}", flush=True)
    if not partitions:
        esp_id, root_id = str(uuid.uuid4()), str(uuid.uuid4())
        command("sfdisk", "--wipe", "never", "--wipe-partitions", "never", disk["path"],
                input=f"label: gpt\nsize=1GiB,type={ESP_TYPE},uuid={esp_id}\ntype={root_type()},uuid={root_id}\n")
        command("udevadm", "settle")
        _, partitions = check_target(disk_id, [esp_id, root_id])
    esp, root = (node["path"] for node in partitions)
    command("mkfs.fat", "-F", "32", "-n", "PRATAEFI", esp)
    command("mkfs.btrfs", "-L", "prataos", root)
    command("udevadm", "settle")

    def entry(path, fs, mountpoint):
        return {"device": path, "fs": fs, "fsName": fs, "mountPoint": mountpoint,
                "uuid": command("blkid", "-p", "-s", "UUID", "-o", "value", path).strip()}

    return [entry(root, "btrfs", "/"), entry(esp, "fat32", "/boot/efi")]


def run():
    import libcalamares

    try:
        with open("/run/prata-storage.lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            partitions = apply_storage()
        storage = libcalamares.globalstorage
        storage.insert("partitions", partitions)
        storage.insert("firmwareType", "efi")
        storage.insert("efiSystemPartition", "/boot/efi")
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        return "Instalação interrompida", str(error)
    return None
