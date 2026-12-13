#!/usr/bin/env bash
# Sign the one source-built GPKG before it may enter the Live cache.
set +x
set -euo pipefail
umask 077
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# == 3 && $EUID == 0 && -t 0 && -t 2 ]] ||
    fail 'Uso: sign-recovered-calamares.sh SEED_COMPILADO CHAVEIRO_PUBLICO DESTINO_VAZIO, em um terminal root.'
source_seed=$(realpath -e -- "$1")
ring=$(realpath -e -- "$2")
destination=$(realpath -e -- "$3")
home=$(realpath -e -- "${RELEASE_GNUPGHOME:?Abra a sessão privada de assinatura}")
[[ $home == /run/prata-signing.*/gnupg && $(stat -c '%u:%a' -- "$home") == 0:700 &&
    $(findmnt -nro FSTYPE -T "$home") == tmpfs ]] || fail 'Use a sessão privada de assinatura em tmpfs.'
[[ -d $destination && $destination != "$source_seed" && $destination != "$source_seed/"* &&
    -z $(find "$destination" -mindepth 1 -maxdepth 1 -print -quit) ]] || fail 'Use um destino novo e vazio.'
fingerprint=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
shopt -s nullglob
packages=("$source_seed/binpkgs/app-admin/calamares/"calamares-3.4.2-r2-*.gpkg.tar)
[[ ${#packages[@]} == 1 && ${packages[0]##*/} =~ ^calamares-3\.4\.2-r2-[0-9]+\.gpkg\.tar$ ]] ||
    fail 'O seed deve conter apenas uma instância aprovada do Calamares r2.'
package=${packages[0]#"$source_seed/"}
files=(build.txt portage-plan.txt portage-build.txt "$package")
for file in "${files[@]}"; do
    [[ -f $source_seed/$file && $(realpath -e -- "$source_seed/$file") == "$source_seed/$file" ]] ||
        fail 'Arquivo ausente ou link no seed.'
    (
        cd -- "$source_seed"
        awk -v file="./$file" '$2==file {print; ++n} END{exit n!=1}' SHA256SUMS | sha256sum --strict -c -
    )
    install -Dm600 -- "$source_seed/$file" "$destination/$file"
done
grep -Fxq 'snapshot=c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c' "$destination/build.txt"
grep -Fxq 'tree=live' "$destination/build.txt"
gpg --batch --no-options --homedir "$home" --with-colons --show-keys "$ring" |
    awk -F: -v fp="$fingerprint" '$1=="pub" {primary=1; ++n} $1=="fpr" && primary {if ($10==fp) ++ok; primary=0} END{exit n!=1 || ok!=1}'
export GPG_TTY BINPKG_GPG_SIGNING_GPG_HOME="$home" BINPKG_GPG_SIGNING_KEY="$fingerprint!"
GPG_TTY=$(tty)
gpkg-sign --allow-unsigned "$destination/$package"
(
    cd -- "$destination"
    sha256sum -- "${files[@]/#/./}" > SHA256SUMS
    gpg --no-options --homedir "$home" --local-user "$fingerprint!" --detach-sign SHA256SUMS
    gpgv --status-fd 1 --keyring "$ring" SHA256SUMS.sig SHA256SUMS |
        awk -v fp="$fingerprint" '$2=="VALIDSIG" && $3==fp {++ok} END{exit ok!=1}'
    sha256sum --strict -c SHA256SUMS
)
printf 'PRATA_CALAMARES_SEED_ASSINADO=%s\n' "$destination"
