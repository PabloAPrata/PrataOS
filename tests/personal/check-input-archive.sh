#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/../.."
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
mkdir -p "$work"/{gnupg,stage/distfiles,gentoo/cat/pkg,overlay,cache}
chmod 700 "$work/gnupg"
printf 'fonte autenticada\n' > "$work/cache/source.tar.xz"
printf 'fonte alterada\n' > "$work/cache/bad.tar.xz"
digest=$(sha512sum "$work/cache/source.tar.xz" | cut -d' ' -f1)
printf 'DIST source.tar.xz %s SHA512 %s\nDIST bad.tar.xz %s SHA512 %s\n' \
    "$(stat -c %s "$work/cache/source.tar.xz")" "$digest" \
    "$(stat -c %s "$work/cache/bad.tar.xz")" "$digest" > "$work/gentoo/cat/pkg/Manifest"
printf 'source.tar.xz\n' > "$work/required"
python3 build/archive-distfiles.py "$work/stage/distfiles" "$work/gentoo" "$work/overlay" \
    "$work/required" "$work/cache" > "$work/stage/distfiles.sha512"
(cd "$work/stage/distfiles"; sha512sum --strict -c ../distfiles.sha512)
[[ ! -e $work/stage/distfiles/bad.tar.xz ]]
printf 'missing.tar.xz\n' > "$work/required"
mkdir "$work/retry"
if python3 build/archive-distfiles.py "$work/retry" "$work/gentoo" "$work/overlay" \
    "$work/required" "$work/cache" >/dev/null 2>&1; then
    echo 'O teste aceitou uma lista obrigatória incompleta.' >&2
    exit 1
fi

gpg --batch --homedir "$work/gnupg" --passphrase '' --quick-gen-key 'PrataOS Archive Fixture' ed25519 sign 0
gpg --batch --homedir "$work/gnupg" --export > "$work/pub.gpg"
key=$(gpg --batch --homedir "$work/gnupg" --with-colons --list-keys |
    awk -F: '$1=="fpr" && !seen++ {print $10} END{exit !seen}')
(
    cd "$work/stage"
    sha256sum ./distfiles.sha512 ./distfiles/source.tar.xz > SHA256SUMS
    gpg --batch --homedir "$work/gnupg" --detach-sign SHA256SUMS
)
bash build/verify-personal-archive.sh "$work/stage" "$work/pub.gpg" "$key"
touch "$work/stage/unlisted"
if bash build/verify-personal-archive.sh "$work/stage" "$work/pub.gpg" "$key" >/dev/null 2>&1; then
    echo 'O verificador aceitou um arquivo sem manifesto.' >&2
    exit 1
fi
rm -- "$work/stage/unlisted"
printf 'alteração\n' >> "$work/stage/distfiles/source.tar.xz"
if bash build/verify-personal-archive.sh "$work/stage" "$work/pub.gpg" "$key" >/dev/null 2>&1; then
    echo 'O verificador aceitou conteúdo alterado.' >&2
    exit 1
fi
