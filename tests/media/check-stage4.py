"""Check portable Stage 4 invariants while streaming the compressed archive."""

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


def check_stage4(archive_path):
    required = {
        "etc/machine-id",
        "etc/fstab",
        "etc/shadow",
        "usr/lib64/libcanberra-0.30/libcanberra-pulse.so",
        "usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/prata-remove-unavailable-discover.js",
    }
    forbidden = (
        "etc/ssh/ssh_host_",
        "etc/portage/gnupg/",
        "etc/NetworkManager/system-connections/",
        "root/",
        "home/",
    )
    seen_executables = set()
    seen_pkg_records = set()
    seen_desktop = set()
    with subprocess.Popen(["zstd", "-qdc", "--", archive_path], stdout=subprocess.PIPE) as source:
        with source.stdout, tarfile.open(fileobj=source.stdout, mode="r|") as archive:
            for member in archive:
                path = member.name.removeprefix("./")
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


if __name__ == "__main__":
    check_stage4(sys.argv[1])
