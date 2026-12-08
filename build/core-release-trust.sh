#!/usr/bin/env bash
set -euo pipefail
umask 077
export LC_ALL=C

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/installer/core-payload.sh"

usage() {
    printf '%s\n' 'Uso: core-release-trust.sh reference DIRETÓRIO_PAYLOAD' \
        '     core-release-trust.sh package DIRETÓRIO_PAYLOAD REFERÊNCIA ASSINATURA CHAVEIRO_PÚBLICO FINGERPRINT NOVO_DIRETÓRIO' >&2
    exit 2
}

fail() {
    printf 'Pacote de confiança Core/Full: %s\n' "$1" >&2
    exit 1
}

case ${1-} in
    reference) [[ $# == 2 ]] || usage ;;
    package) [[ $# == 7 ]] || usage ;;
    *) usage ;;
esac
mode=$1
payload=$(realpath -e -- "$2")
manifest=$(prata_core_manifest "$payload" release) || fail 'Manifesto Core/Full inválido ou incompleto.'
edition=$(prata_payload_edition "$manifest") || fail 'Edição inválida.'
record=PRATA_${edition^^}_MANIFEST_V1
digest=$(prata_core_manifest_digest "$manifest")
if [[ $mode == reference ]]; then
    prata_core_verify_files "$payload" "$manifest" >&2
    printf '%s\t%s\n' "$record" "$digest"
    exit 0
fi

prata_core_verify_files "$payload" "$manifest" >&2 || fail 'Integridade do payload rejeitada.'
reference=$3
signature=$4
keyring=$5
fingerprint=${6^^}
destination=$7
[[ $fingerprint =~ ^[A-F0-9]{40}$|^[A-F0-9]{64}$ ]] || fail 'Informe o fingerprint completo do release.'
for file in "$reference" "$signature" "$keyring"; do
    [[ -s $file && -f $file && ! -L $file ]] || fail "Arquivo regular obrigatório: $file"
done
[[ ! -e $destination && ! -L $destination ]] || fail 'O diretório de saída já existe.'
parent=$(realpath -e -- "$(dirname -- "$destination")")
destination=$parent/$(basename -- "$destination")
stage=$(mktemp -d "$parent/.prata-core-trust.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
work=$stage/trust
mkdir -p "$work" "$stage/gnupg"
install -m644 -- "$reference" "$work/$edition-manifest.ref"
install -m644 -- "$signature" "$work/$edition-manifest.ref.sig"
install -m644 -- "$keyring" "$work/releases.gpg"

printf '%s\t%s\n' "$record" "$digest" |
    cmp -s - "$work/$edition-manifest.ref" || fail 'A referência não corresponde ao manifesto do payload.'

# A pinned single primary key limits what the runtime gpgv keyring can trust.
gpg --no-options --batch --homedir "$stage/gnupg" --with-colons --show-keys "$work/releases.gpg" |
    awk -F: -v expected="$fingerprint" '
        $1 == "sec" || $1 == "ssb" { exit 1 }
        $1 == "pub" { primaries++; following=1; if ($2 ~ /[redi]/) exit 1; next }
        $1 == "fpr" && following { primary=$10; following=0 }
        END { if (primaries != 1 || primary != expected) exit 1 }
    ' || fail 'Chaveiro inválido ou diferente do fingerprint aprovado.'
gpgv --homedir "$stage/gnupg" --weak-digest SHA1 --keyring "$work/releases.gpg" \
    "$work/$edition-manifest.ref.sig" "$work/$edition-manifest.ref" || fail 'Assinatura rejeitada.'

chmod 0755 "$work"
mv -T --no-clobber -- "$work" "$destination"
[[ ! -e $work ]] || fail 'O diretório de saída foi criado por outro processo.'
printf 'Pacote público verificado em %s\n' "$destination"
