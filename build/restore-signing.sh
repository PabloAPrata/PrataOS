#!/usr/bin/env bash
set +x
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/../tests/personal/candidate-common.sh"
[[ ( $# == 3 || $# == 4 ) && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: restore-signing.sh RUN BACKUP_ROOT RELEASE_GNUPGHOME [TOOLS_ROOT]'
check_destination
id=$1
backup=$(realpath -e -- "$2")
release_home=$(realpath -e -- "$3")
run=$destination/runs/$id
project_root=$(realpath -e -- "$ops/../..")
[[ -t 0 && $(findmnt -T /run -nro FSTYPE) == tmpfs ]] ||
    fail 'Execute no terminal nativo com /run em tmpfs.'
[[ -f $run/packages.ok && -f $run/kernel.ok &&
    $(cat "$run/commit") == "${id%%.*}"* &&
    $(cat "$run/inputs/secure-boot") == signed ]] || fail 'RUN inesperado.'
for directory in "$backup" "$release_home"; do
    [[ -d $directory && $(stat -c '%u:%a' "$directory") == 0:700 &&
        $directory != "$destination" && $directory != "$destination/"* &&
        $directory != "$project_root" && $directory != "$project_root/"* ]] ||
        fail 'Use diretórios privados externos, root:0700.'
done
[[ ${backup##*/} == prata-signing-backup.* ]] || fail 'Diretório de backup inesperado.'
for file in signing-keys.tar.gpg SHA256SUMS; do
    [[ -f $backup/$file && ! -L $backup/$file &&
        $(stat -c '%u:%a' "$backup/$file") == 0:600 ]] || fail "Permissões inválidas: $file"
done
(
    cd "$backup"
    awk '$2=="signing-keys.tar.gpg" {print; ++n} END {exit n!=1}' SHA256SUMS |
        sha256sum --strict -c -
)
(
    cd "$run/inputs"
    awk '$2 ~ /^(sb-(efi|module)\.pem|sb-(stub|refind)\.efi|release\.gpg|release-key)$/ {
        print; ++n[$2]; ++total
    } END {exit length(n)!=6 || total!=6}' SHA256SUMS | sha256sum --strict -c -
)

if [[ $# == 4 ]]; then
    tools_root=$(realpath -e -- "$4")
    qa_sbverify "$tools_root" >/dev/null
    cmp "$tools_root/efi/linuxx64.efi.stub" "$run/inputs/sb-stub.efi"
    cmp "$tools_root/efi/refind_x64.efi" "$run/inputs/sb-refind.efi"
else
    for tool in ukify sbsign sbverify; do command -v "$tool" >/dev/null; done
fi

export GPG_TTY=$(tty)
signing=$(mktemp -d /run/prata-signing.XXXXXXXX)
cleanup() {
    rm -f -- "$signing"/{efi.key,efi.pem,module.key,module.pem,build.env}
    rmdir -- "$signing"
}
trap cleanup EXIT
gpg --homedir "$release_home" --decrypt "$backup/signing-keys.tar.gpg" |
    python3 -c '
from pathlib import Path
import os
import sys
import tarfile

expected = {"efi.key", "efi.pem", "module.key", "module.pem"}
seen = set()
os.umask(0o077)
destination = Path(sys.argv[1])
with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as archive:
    for member in archive:
        if (member.name not in expected or member.name in seen
                or not member.isfile() or not 0 < member.size <= 16384):
            raise SystemExit("Entrada inesperada no backup.")
        with (destination / member.name).open("xb") as target:
            target.write(archive.extractfile(member).read())
        seen.add(member.name)
while sys.stdin.buffer.read(65536):
    pass
if seen != expected:
    raise SystemExit("Backup incompleto.")
' "$signing"

private_env=$signing/build.env
{
    if [[ $# == 4 ]]; then printf 'PATH=%q:$PATH\n' "$tools_root/bin"; fi
    printf 'SB_REFIND=%q\n' "$run/inputs/sb-refind.efi"
    printf 'SB_STUB=%q\n' "$run/inputs/sb-stub.efi"
    printf 'RELEASE_GNUPGHOME=%q\n' "$release_home"
    printf 'SB_EFI_CERT=%q\nSB_EFI_KEY=%q\n' "$signing/efi.pem" "$signing/efi.key"
    printf 'SB_MODULE_CERT=%q\nSB_MODULE_KEY=%q\n' "$signing/module.pem" "$signing/module.key"
} > "$private_env"
bash "$script_dir/validate-signing.sh" "$id" "$private_env" "$backup"
trap - EXIT
printf 'PRIVATE_ENV=%s\n' "$private_env"
