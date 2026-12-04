"""Check portable Stage 4 invariants while streaming the compressed archive."""

import subprocess
import sys
import tarfile


def check_stage4(archive_path):
    required = {"etc/machine-id", "etc/fstab", "etc/shadow"}
    forbidden = (
        "etc/ssh/ssh_host_",
        "etc/portage/gnupg/",
        "etc/NetworkManager/system-connections/",
        "root/",
        "home/",
    )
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
                required.discard(path)
        if source.wait():
            raise ValueError("Falha ao descompactar o Stage 4")
    if required:
        raise ValueError(f"Arquivos obrigatórios ausentes: {', '.join(sorted(required))}")
    print("Stage 4 sem identidade de máquina, credenciais locais ou chaves de host.")


if __name__ == "__main__":
    check_stage4(sys.argv[1])
