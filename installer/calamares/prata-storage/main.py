from html import escape
import json
import os
from pathlib import Path
import pwd
import re
import stat
import sys
import subprocess
import uuid
import xml.etree.ElementTree as ET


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


GIB = 1024**3
MIN_ROOT = 28 * GIB
PLAN_NAME = "PRATA_STORAGE_PLAN"
COLUMNS = "PATH,TYPE,SIZE,RO,MAJ:MIN,MODEL,SERIAL,WWN,MOUNTPOINTS,PTTYPE,PARTTYPE,PARTUUID"


def command(*args, **kwargs):
    return subprocess.run(args, check=True, text=True, capture_output=True, **kwargs).stdout


def dialog(*args):
    result = subprocess.run(["/usr/bin/zenity", *args], text=True, stdout=subprocess.PIPE)
    if result.returncode == 1:
        raise Cancelled()
    result.check_returncode()
    return result.stdout.rstrip("\n")


class Cancelled(Exception):
    pass


def select(title, columns, rows):
    if not rows:
        raise ValueError(f"Nenhuma opção segura disponível: {title}.")
    args = ["--list", "--width=760", "--height=460", "--print-column=1", f"--title={title}"]
    args += [f"--column={column}" for column in columns]
    return dialog(*args, "--", *(str(item) for row in rows for item in row))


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
    if node.get("maj:min") and any((Path("/sys/dev/block") / node["maj:min"] / "holders").glob("*")):
        raise ValueError(f"Dispositivo com dependências ativas: {node['path']}")
    for child in node.get("children", []):
        available(child)


def signature_free(node):
    result = json.loads(command("wipefs", "--no-act", "--json", node["path"]))
    if result["signatures"]:
        raise ValueError(f"Assinatura de partição ou filesystem presente: {node['path']}")


def check_target(disk_id, part_ids, *, append=False):
    disk = device(disk_id, "/dev/disk/by-id", "disk")
    available(disk)
    sequence = Path("/sys/dev/block") / disk["maj:min"] / "diskseq"
    disk["diskseq"] = sequence.read_text().strip()
    if disk["size"] < 30 * 1024**3:
        raise ValueError("O destino precisa de pelo menos 30 GiB.")
    if not part_ids and not append:
        signature_free(disk)
        if disk.get("children") or disk["pttype"]:
            raise ValueError("O modo disco vazio requer um disco sem tabela e sem partições.")
        return disk, []
    if disk["pttype"] != "gpt":
        raise ValueError("O modo preparado requer GPT.")
    if part_ids and (len(part_ids) != 2 or len(set(part_ids)) != 2):
        raise ValueError("Selecione uma ESP e uma raiz distintas.")
    partitions = [device(part, "/dev/disk/by-partuuid", "part") for part in part_ids]
    direct = {child["path"] for child in disk.get("children", [])}
    secure = SECURE_INSTALL.exists()
    minimum_esp = (1024 if secure else 512) * 1024**2
    if secure and any((child.get("parttype") or "").lower() == SECURE_LINUX_TYPE
                      and (not partitions or child["path"] != partitions[1]["path"])
                      for child in disk.get("children", [])):
        raise ValueError("O disco tem outra partição GPT root x86-64.")
    for node, expected, minimum in zip(partitions, (ESP_TYPE, root_type()), (minimum_esp, 28 * 1024**3)):
        if node["path"] not in direct or node["parttype"].lower() != expected or node["size"] < minimum:
            raise ValueError(f"Partição fora do disco, tipo ou capacidade exigida: {node['path']}")
        available(node)
        signature_free(node)
    return disk, partitions


def verify_payload():
    command("/usr/libexec/prata-verify-payload", str(PAYLOAD))


def require_install_mode():
    if not Path("/sys/firmware/efi").is_dir():
        raise ValueError("Inicie a Live em UEFI para instalar.")
    if SECURE_INSTALL.exists():
        require_secure_boot()


def read_gpt(disk):
    table = json.loads(command("sfdisk", "--json", disk["path"]))["partitiontable"]
    if table["label"] != "gpt" or table["unit"] != "sectors":
        raise ValueError("Tabela GPT em setores necessária.")
    return table


def require_protective_mbr(path):
    with Path(path).open("rb", buffering=0) as disk:
        mbr = disk.read(512)
    if len(mbr) != 512 or mbr[510:] != b"\x55\xaa" or sorted(mbr[450:511:16]) != [0, 0, 0, 0xEE]:
        raise ValueError("A inclusão exige MBR protetora simples; disco híbrido é recusado.")


def free_extents(table):
    sector = table["sectorsize"]
    if sector not in (512, 4096):
        raise ValueError("Tamanho de setor GPT não suportado.")
    first, end = table["firstlba"], table["lastlba"] + 1
    alignment = 1024**2 // sector
    sizes = (GIB // sector, MIN_ROOT // sector)

    def usable(left, right):
        start = ((left + alignment - 1) // alignment) * alignment
        stop = (right // alignment) * alignment
        return (start, stop) if stop - start >= sum(sizes) else None

    for part in sorted(table.get("partitions", []), key=lambda p: p["start"]):
        start, size = part["start"], part["size"]
        if start < first or size <= 0 or start + size > end:
            raise ValueError("GPT com limites inválidos ou sobreposição.")
        if gap := usable(first, start):
            yield gap
        first = start + size
    if gap := usable(first, end):
        yield gap


def partition_shapes(table, start, stop):
    esp_size = GIB // table["sectorsize"]
    return [(start, esp_size, ESP_TYPE), (start + esp_size, stop - start - esp_size, root_type())]


def selected_disk():
    disks = {}
    for link in sorted(Path("/dev/disk/by-id").glob("*")):
        if link.is_symlink():
            try:
                resolved = link.resolve(strict=True)
            except FileNotFoundError:
                continue
            # Group aliases without discarding different disks with the same model.
            if resolved in disks:
                continue
            try:
                disk = device(link.name, "/dev/disk/by-id", "disk")
                available(disk)
            except (OSError, ValueError, subprocess.CalledProcessError):
                continue
            if disk["size"] >= 30 * GIB and disk["pttype"] in (None, "", "gpt"):
                disks[resolved] = disk, link.name
    return select("Disco de instalação do PrataOS", ("ID estável", "Dispositivo", "Modelo", "GiB"),
                  [(key, d["path"], d.get("model") or "", f"{d['size'] / GIB:.1f}")
                   for d, key in disks.values()])


def select_partition(disk, kind, size, title):
    rows = []
    for child in disk.get("children", []):
        if child["parttype"] != kind or child["size"] < size or not child["partuuid"]:
            continue
        try:
            signature_free(child)
        except ValueError:
            continue
        rows.append((child["partuuid"], child["path"], f"{child['size'] / GIB:.2f}"))
    return select(title, ("PARTUUID", "Dispositivo", "GiB"), rows)


def xkb_sources():
    for directory in ("/usr/share/xkeyboard-config-2", "/usr/share/X11/xkb"):
        rules = Path(directory, "rules/evdev.xml")
        if rules.is_file():
            break
    else:
        raise ValueError("Catálogo de leiautes XKB indisponível.")
    db = ET.parse(rules)
    for layout in db.findall("./layoutList/layout"):
        name = layout.findtext("./configItem/name")
        if not re.fullmatch(r"[A-Za-z0-9_-]+", name or ""):
            continue
        yield name, layout.findtext("./configItem/description") or name
        for variant in layout.findall("./variantList/variant/configItem"):
            value = variant.findtext("name")
            if re.fullmatch(r"[A-Za-z0-9_-]+", value or ""):
                yield f"{name}+{value}", variant.findtext("description") or value


def configure_live_keyboard(source):
    user = pwd.getpwnam("live")
    runtime = f"/run/user/{user.pw_uid}"
    bus = Path(runtime, "bus")
    if not bus.is_socket() or bus.stat().st_uid != user.pw_uid:
        raise ValueError("Barramento da sessão GNOME Live indisponível.")
    command("runuser", "-u", user.pw_name, "--", "/usr/bin/env", "-i",
            "PATH=/usr/bin:/bin", f"HOME={user.pw_dir}", f"XDG_RUNTIME_DIR={runtime}",
            f"DBUS_SESSION_BUS_ADDRESS=unix:path={bus}", "/usr/bin/gsettings", "set",
            "org.gnome.desktop.input-sources", "sources", f"[('xkb', '{source}')]")


def storage_summary(plan):
    disk, partitions = plan["disk"], plan["partitions"]
    heading = f"{disk['path']} | {disk.get('model') or ''} | {disk['size'] / GIB:.2f} GiB"
    if plan["mode"] == "empty":
        changes = "Criar GPT, ESP de 1 GiB e raiz no espaço restante."
    elif plan["mode"] == "append":
        sector = plan["gpt"]["sectorsize"]
        changes = "\n".join(
            f"Criar {name}: setores {start} a {start + size - 1}, {size * sector / GIB:.2f} GiB."
            for name, (start, size, _) in zip(("ESP", "raiz"), plan["shapes"]))
    else:
        changes = "Manter GPT e usar as duas partições vazias selecionadas."
    esp, root = (p["path"] for p in partitions) if partitions else ("nova ESP", "nova raiz")
    boot = "rEFInd e UKIs assinadas" if SECURE_INSTALL.exists() else "GRUB UEFI"
    return (f"{heading}\nID: {plan['disk_id']}\n\n{changes}\n"
            f"Formatar {esp} em FAT32 (PRATAEFI) e montar em /boot/efi.\n"
            f"Formatar {root} em Btrfs (prataos) e montar em /.\n"
            f"Extrair o payload autenticado para / e instalar {boot} na ESP dedicada.\n"
            "Preservar as demais partições, a ESP do Windows e as entradas UEFI existentes.\n"
            f"Teclado GNOME Live e instalado: {plan['keyboard']}.\n\n"
            "A gravação só começa após a confirmação final no Calamares.")


def prepare():
    require_install_mode()
    disk_id = selected_disk()
    disk = device(disk_id, "/dev/disk/by-id", "disk")
    available(disk)
    mode = "empty"
    if disk["pttype"] == "gpt":
        mode = select("Particionamento manual", ("Modo", "Operação"),
                      [("prepared", "Escolher ESP e raiz vazias existentes"),
                       ("append", "Criar ESP e raiz em uma área GPT livre")])
    plan = {"disk_id": disk_id, "mode": mode, "part_ids": [], "shapes": []}
    if mode == "prepared":
        plan["part_ids"] = [
            select_partition(disk, ESP_TYPE, GIB if SECURE_INSTALL.exists() else GIB // 2,
                             "Selecione a ESP dedicada vazia"),
            select_partition(disk, root_type(), MIN_ROOT, "Selecione a raiz PrataOS vazia"),
        ]
    elif mode not in ("empty", "append"):
        raise ValueError("Modo de armazenamento inválido.")
    plan["disk"], plan["partitions"] = check_target(disk_id, plan["part_ids"], append=mode == "append")
    plan["gpt"] = read_gpt(plan["disk"]) if plan["disk"]["pttype"] == "gpt" else None
    if mode == "append":
        table = plan["gpt"]
        require_protective_mbr(plan["disk"]["path"])
        gaps = {str(start): (start, stop) for start, stop in free_extents(table)}
        sector = table["sectorsize"]
        gap = select("Selecione a área livre na GPT", ("Primeiro setor", "Último setor", "GiB"),
                     [(start, stop - 1, f"{(stop - start) * sector / GIB:.2f}") for start, stop in gaps.values()])
        start, limit = gaps[gap]
        maximum = (limit - start) * sector // GIB - 1
        size = int(dialog("--scale", "--title=Tamanho da raiz PrataOS", "--text=Raiz Btrfs em GiB (mais ESP de 1 GiB)",
                          "--min-value=28", f"--max-value={maximum}", f"--value={maximum}"))
        if not 28 <= size <= maximum:
            raise ValueError("Tamanho da raiz fora da área selecionada.")
        plan["shapes"] = partition_shapes(table, start, start + (size + 1) * GIB // sector)
    sources = dict(xkb_sources())
    common = {"br": "Português (Brasil, ABNT2)", "us+intl": "Inglês (EUA, internacional)"}
    keyboard = select("Teclado PrataOS", ("Código XKB", "Layout ou variante"),
                      [(key, common[key]) for key in common if key in sources] +
                      [(key, name) for key, name in sources.items() if key not in common])
    if keyboard not in sources:
        raise ValueError("Layout de teclado não reconhecido.")
    configure_live_keyboard(keyboard)
    plan["keyboard"] = keyboard
    typed = dialog("--entry", "--title=Revisar operações de armazenamento",
                   f"--text={escape(storage_summary(plan))}\n\nDigite o ID do disco para aceitar o plano.")
    if typed != disk_id:
        raise ValueError("O identificador digitado não corresponde ao disco selecionado.")
    return plan


def verify_appended(before, after, ids, shapes):
    def by_id(table):
        return {p["uuid"].lower(): p for p in table.get("partitions", [])}

    old, new = by_id(before), by_id(after)
    if ({k: v for k, v in after.items() if k != "partitions"} !=
            {k: v for k, v in before.items() if k != "partitions"} or
            new.keys() != old.keys() | set(ids) or any(new[k] != p for k, p in old.items())):
        raise ValueError("GPT após inclusão diverge do plano; formatação bloqueada.")
    for part_id, (start, size, kind) in zip(ids, shapes):
        part = new[part_id]
        if (part["start"], part["size"], part["type"].lower()) != (start, size, kind):
            raise ValueError("Limites ou tipo da nova partição divergiram do plano.")


def apply_storage(plan):
    require_install_mode()
    mode, disk_id, ids = plan["mode"], plan["disk_id"], plan["part_ids"]
    if mode not in ("empty", "append", "prepared") or bool(ids) != (mode == "prepared"):
        raise ValueError("Plano de armazenamento inválido.")
    verify_payload()
    disk, partitions = check_target(disk_id, ids, append=mode == "append")
    if (disk, partitions) != (plan["disk"], plan["partitions"]):
        raise ValueError("O destino mudou após a confirmação.")
    if plan["gpt"] is not None and read_gpt(disk) != plan["gpt"]:
        raise ValueError("A GPT mudou após a confirmação.")
    print(storage_summary(plan), flush=True)
    if mode != "prepared":
        ids = [str(uuid.uuid4()), str(uuid.uuid4())]
        args = ["sfdisk", "--lock=yes", "--wipe", "never", "--wipe-partitions", "never"]
        if mode == "append":
            table = plan["gpt"]
            shapes = [tuple(shape) for shape in plan["shapes"]]
            if len(shapes) != 2:
                raise ValueError("Plano de partições incompleto.")
            start = shapes[0][0]
            stop = shapes[1][0] + shapes[1][1]
            if (shapes != partition_shapes(table, start, stop) or
                    not any(start == left and start + (GIB + MIN_ROOT) // table["sectorsize"] <= stop <= right
                            for left, right in free_extents(table))):
                raise ValueError("O plano ultrapassa a área GPT livre.")
            require_protective_mbr(disk["path"])
            command("sfdisk", "--verify", disk["path"])
            spec = "".join(f"start={first},size={size},type={kind},uuid={part_id}\n"
                           for (first, size, kind), part_id in zip(shapes, ids))
            command(*args, "--append", disk["path"], input=spec)
            verify_appended(table, read_gpt(disk), ids, shapes)
        else:
            command(*args, disk["path"], input=f"label: gpt\nsize=1GiB,type={ESP_TYPE},uuid={ids[0]}\n"
                    f"type={root_type()},uuid={ids[1]}\n")
        command("udevadm", "settle")
        updated, partitions = check_target(disk_id, ids)
        if any(updated[k] != disk[k] for k in ("diskseq", "maj:min", "size")):
            raise ValueError("O disco mudou durante a aplicação do plano.")
    esp, root = (node["path"] for node in partitions)
    command("mkfs.fat", "-F", "32", "-n", "PRATAEFI", esp)
    command("mkfs.btrfs", "-L", "prataos", root)
    command("udevadm", "settle")

    def entry(path, fs, mountpoint):
        return {"device": path, "fs": fs, "fsName": fs, "mountPoint": mountpoint,
                "uuid": command("blkid", "-p", "-s", "UUID", "-o", "value", path).strip()}

    return [entry(root, "btrfs", "/"), entry(esp, "fat32", "/boot/efi")]


def load_plan():
    path = Path(os.environ[PLAN_NAME])
    if (path.name != "plan.json" or path.parent.parent != Path("/run") or
            not path.parent.name.startswith("prata-installer.")):
        raise ValueError("Caminho do plano de instalação inválido.")
    for item, mode in ((path.parent, stat.S_IFDIR | 0o700), (path, stat.S_IFREG | 0o600)):
        info = item.lstat()
        if info.st_uid != 0 or info.st_mode != mode:
            raise ValueError("Plano de instalação sem proteção.")
    return json.loads(path.read_text())


def run():
    import libcalamares

    try:
        plan = load_plan()
        storage = libcalamares.globalstorage
        storage.insert("partitions", apply_storage(plan))
        storage.insert("firmwareType", "efi")
        storage.insert("efiSystemPartition", "/boot/efi")
        storage.insert("prataKeyboard", plan["keyboard"])
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError) as error:
        return "Instalação interrompida", error_detail(error)
    return None


def error_detail(error):
    if isinstance(error, subprocess.CalledProcessError) and error.stderr:
        return f"{error}\n{error.stderr.strip()}"
    return str(error)


if __name__ == "__main__":
    if len(sys.argv) != 2 or os.geteuid() != 0:
        sys.exit(2)
    try:
        with Path(sys.argv[1]).open("x") as output:
            json.dump(prepare(), output)
    except Cancelled:
        sys.exit(1)
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError) as error:
        print(error_detail(error), file=sys.stderr)
        dialog("--error", "--title=Instalador PrataOS", f"--text={escape(error_detail(error))}")
        sys.exit(2)
