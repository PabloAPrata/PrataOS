#!/usr/bin/env bash
# Create an independent signing identity for a builder's own images.
set -euo pipefail
umask 077
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
[[ $# == 1 && $EUID == 0 && -t 0 ]] || {
    echo 'Uso em terminal root interativo: prepare-local-build-identity.sh DIRETÓRIO_NOVO' >&2
    exit 2
}
destination=$(realpath -m -- "$1")
build_root=$(realpath -e -- "${BUILD_ROOT:?Informe BUILD_ROOT}")
[[ $destination != "$project" && $destination != "$project/"* &&
    $destination != "$build_root" && $destination != "$build_root/"* && ! -e $destination ]] || {
    echo 'Use um diretório novo fora da receita e da saída de build.' >&2
    exit 1
}
mkdir -m 700 -- "$destination"
install -dm700 "$destination/gnupg"
export GPG_TTY
GPG_TTY=$(tty)
gpg --homedir "$destination/gnupg" --quick-generate-key 'PrataOS Local Build' rsa3072 sign 0
fingerprint=$(gpg --homedir "$destination/gnupg" --with-colons --list-keys |
    awk -F: '$1=="pub" {++n} $1=="fpr" && !fp {fp=$10} END{if (n==1) print fp; else exit 1}')
[[ $fingerprint =~ ^[A-F0-9]{40}$ ]]
gpg --homedir "$destination/gnupg" --export "$fingerprint" > "$destination/release.gpg"
openssl req -new -x509 -newkey rsa:3072 -noenc -sha256 -days 3650 \
    -subj '/CN=PrataOS Local Kernel Modules/' -out "$destination/module.pem" -keyout "$destination/module.key"
{
    printf 'export RELEASE_GNUPGHOME=%q RELEASE_KEYRING=%q RELEASE_KEY=%q\n' \
        "$destination/gnupg" "$destination/release.gpg" "$fingerprint"
    printf 'export SB_MODULE_CERT=%q SB_MODULE_KEY=%q\n' "$destination/module.pem" "$destination/module.key"
} > "$destination/prata-local.env"
printf 'Identidade local preparada. Carregue %q\n' "$destination/prata-local.env"
