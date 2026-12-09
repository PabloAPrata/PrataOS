"""Check portable Stage 4 invariants while streaming the compressed archive."""

import hashlib
from pathlib import Path
import subprocess
import sys
import tarfile

# Aplicativos obrigatorios do conjunto Core: executavel (quando existe),
# registro de Portage e arquivo .desktop (quando existe) devem estar presentes
# no Stage 4 antes do empacotamento.
REQUIRED_APPS = (
    {
        "name": "konsole",
        "executable": "usr/bin/konsole",
        "pkg_prefix": "var/db/pkg/kde-apps/konsole-",
        "desktop_substr": "konsole",
    },
    {
        "name": "dolphin",
        "executable": "usr/bin/dolphin",
        "pkg_prefix": "var/db/pkg/kde-apps/dolphin-",
        "desktop_substr": "dolphin",
    },
    {
        "name": "ark",
        "executable": "usr/bin/ark",
        "pkg_prefix": "var/db/pkg/kde-apps/ark-",
        "desktop_substr": "ark",
    },
    {
        "name": "spectacle",
        "executable": "usr/bin/spectacle",
        "pkg_prefix": "var/db/pkg/kde-plasma/spectacle-",
        "desktop_substr": "spectacle",
    },
    {
        "name": "gwenview",
        "executable": "usr/bin/gwenview",
        "pkg_prefix": "var/db/pkg/kde-apps/gwenview-",
        "desktop_substr": "gwenview",
    },
    {
        "name": "plasma-nm",
        "executable": None,
        "pkg_prefix": "var/db/pkg/kde-plasma/plasma-nm-",
        "desktop_substr": None,
    },
    {
        "name": "plasma-pa",
        "executable": None,
        "pkg_prefix": "var/db/pkg/kde-plasma/plasma-pa-",
        "desktop_substr": None,
    },
    {
        "name": "kscreen",
        "executable": None,
        "pkg_prefix": "var/db/pkg/kde-plasma/kscreen-",
        "desktop_substr": "kscreen",
    },
    {
        "name": "kinfocenter",
        "executable": "usr/bin/kinfocenter",
        "pkg_prefix": "var/db/pkg/kde-plasma/kinfocenter-",
        "desktop_substr": "kinfocenter",
    },
)


# Ferramentas obrigatorias de armazenamento em ambos os perfis.
REQUIRED_FS_TOOLS = {"mkfs.fat", "fsck.fat", "mkfs.exfat", "fsck.exfat"}
REQUIRED_FS_PACKAGES = {"sys-fs/dosfstools", "sys-fs/exfatprogs"}
PLASMA_UPDATES = "usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates"
PLYMOUTH_THEME = "usr/share/plymouth/themes/prata"
BRANDING_FILES = {
    "etc/plymouth/plymouthd.conf": "config/plymouth/plymouthd.conf",
    **{
        f"{PLYMOUTH_THEME}/{name}": f"config/plymouth/prata/{name}"
        for name in ("prata.plymouth", "prata.script", "logo.png", "track.png", "fill.png")
    },
    "usr/share/icons/hicolor/scalable/apps/prata-launcher-symbolic.svg":
        "config/kde/branding/prata-launcher-symbolic.svg",
    f"{PLASMA_UPDATES}/prata-launcher-icon.js": "config/kde/prata-launcher-icon.js",
    f"{PLASMA_UPDATES}/prata-wallpaper-defaults.js": "config/kde/prata-wallpaper-defaults.js",
    "usr/share/wallpapers/PrataOS-Xenon-2.png": "config/kde/branding/PrataOS-Xenon-2.png",
    "usr/lib/sddm/sddm.conf.d/20-prata-branding.conf": "config/kde/branding/prata-sddm.conf",
    "usr/share/sddm/themes/breeze/theme.conf.user": "config/kde/branding/breeze-theme.conf.user",
}
REQUIRED_BOOT_PACKAGE = "var/db/pkg/sys-boot/plymouth-"


def branding_digests():
    project = Path(__file__).resolve().parents[2]
    artwork = {}
    for directory in ("config/kde/branding", "config/plymouth/prata"):
        for line in (project / directory / "SHA256SUMS").read_text().splitlines():
            digest, name = line.split()
            artwork[f"{directory}/{name}"] = digest
    expected = {}
    for destination, source in BRANDING_FILES.items():
        if source.endswith(".png"):
            expected[destination] = artwork[source]
        else:
            expected[destination] = hashlib.sha256((project / source).read_bytes()).hexdigest()
    return expected


def gamescope_path(path):
    """Detect package records, binaries, Vulkan layers and Flatpak deployments."""
    lower = path.lower()
    return (
        lower.startswith("var/db/pkg/gui-wm/gamescope-")
        or (lower.startswith(("usr/bin/", "usr/sbin/", "usr/local/bin/", "usr/lib/", "usr/lib64/",
                              "usr/share/vulkan/", "etc/vulkan/", "usr/share/applications/",
                              "usr/share/wayland-sessions/", "usr/share/gamescope/"))
            and "gamescope" in lower)
        or (lower.startswith(("var/lib/flatpak/runtime/", "var/lib/flatpak/app/"))
            and "gamescope" in lower.split("/", 5)[4])
    )


def check_stage4(archive_path, without_gamescope=False):
    required = {
        "etc/machine-id",
        "etc/fstab",
        "etc/shadow",
        "usr/lib64/libcanberra-0.30/libcanberra-pulse.so",
        "usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/prata-remove-unavailable-discover.js",
    }
    branding = branding_digests()
    required.update(branding)
    forbidden = (
        "etc/ssh/ssh_host_",
        "etc/portage/gnupg/",
        "etc/NetworkManager/system-connections/",
        "root/",
        "home/",
    )
    seen_plymouth = False
    seen_fs_tools = set()
    seen_fs_packages = set()
    seen_executables = set()
    seen_pkg_records = set()
    seen_desktop = set()
    with subprocess.Popen(["zstd", "-qdc", "--", archive_path], stdout=subprocess.PIPE) as source:
        with source.stdout, tarfile.open(fileobj=source.stdout, mode="r|") as archive:
            for member in archive:
                path = member.name.removeprefix("./")
                if without_gamescope and gamescope_path(path):
                    raise ValueError(f"Gamescope proibido na Full: {path}")
                if path in branding:
                    if not member.isfile() or not member.size:
                        raise ValueError(f"Arquivo de identidade visual inválido: {path}")
                    with archive.extractfile(member) as asset:
                        if hashlib.file_digest(asset, "sha256").hexdigest() != branding[path]:
                            raise ValueError(f"Conteúdo de identidade visual divergente: {path}")
                if path.startswith(REQUIRED_BOOT_PACKAGE):
                    seen_plymouth = True
                directory, _, basename = path.rpartition("/")
                if (directory in {"usr/bin", "usr/sbin", "bin", "sbin"}
                        and basename in REQUIRED_FS_TOOLS
                        and ((member.isfile() and member.mode & 0o111)
                             or member.issym() or member.islnk())):
                    seen_fs_tools.add(basename)
                for package in REQUIRED_FS_PACKAGES:
                    if path.startswith(f"var/db/pkg/{package}-"):
                        seen_fs_packages.add(package)
                if path.startswith(forbidden):
                    raise ValueError(f"Estado local encontrado no Stage 4: {path}")
                if path in {"etc/machine-id", "etc/fstab"} and (not member.isfile() or member.size):
                    raise ValueError(f"Arquivo deveria estar vazio: {path}")
                if path == "etc/shadow":
                    users = archive.extractfile(member).read().decode().splitlines()
                    if any("$" in line.split(":")[1] for line in users if ":" in line):
                        raise ValueError("Stage 4 contém hash de senha de conta local")
                for app in REQUIRED_APPS:
                    if app["executable"] and path == app["executable"] and (member.isfile() or member.issym()):
                        seen_executables.add(app["name"])
                    elif path.startswith(app["pkg_prefix"]):
                        seen_pkg_records.add(app["name"])
                    elif (
                        app["desktop_substr"]
                        and path.startswith("usr/share/applications/")
                        and app["desktop_substr"] in path.rsplit("/", 1)[-1].lower()
                        and member.isfile()
                    ):
                        seen_desktop.add(app["name"])
                required.discard(path)
        if source.wait():
            raise ValueError("Falha ao descompactar o Stage 4")
    if not seen_plymouth:
        raise ValueError("Pacote Plymouth ausente")
    if missing := REQUIRED_FS_TOOLS - seen_fs_tools:
        raise ValueError(f"Ferramentas de armazenamento ausentes: {', '.join(sorted(missing))}")
    if missing := REQUIRED_FS_PACKAGES - seen_fs_packages:
        raise ValueError(f"Pacotes de armazenamento ausentes: {', '.join(sorted(missing))}")
    if required:
        raise ValueError(f"Arquivos obrigatórios ausentes: {', '.join(sorted(required))}")
    for app in REQUIRED_APPS:
        name = app["name"]
        if app["executable"] and name not in seen_executables:
            raise ValueError(f"Executável obrigatório ausente: {app['executable']}")
        if name not in seen_pkg_records:
            raise ValueError(f"Registro de Portage ausente: {app['pkg_prefix']}*")
        if app["desktop_substr"] and name not in seen_desktop:
            raise ValueError(f"Arquivo .desktop ausente para: {name}")
    print("Stage 4 sem identidade de máquina, credenciais locais ou chaves de host.")
    print(f"Aplicativos Core ({len(REQUIRED_APPS)}) presentes: executáveis, registros de Portage e .desktop.")
    print("Identidade visual conferida: Plymouth, Plasma e SDDM Breeze.")


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and sys.argv[2] != "--without-gamescope"):
        raise SystemExit("Uso: check-stage4.py ARQUIVO [--without-gamescope]")
    check_stage4(sys.argv[1], without_gamescope=len(sys.argv) == 3)
