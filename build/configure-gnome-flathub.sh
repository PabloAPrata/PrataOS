#!/usr/bin/env bash
# Executar durante G04, sobre uma copia de empacotamento GNOME na Builder.
set -euo pipefail
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
root=${1:?Informe a raiz de empacotamento G04}
[[ $root =~ ^/var/lib/gentoo-performance/gnome-g04\.[a-zA-Z0-9]+/stage$ && -d $root && ! -L $root && $(realpath -e "$root") == "$root" ]]
[[ -x $root/usr/bin/flatpak ]]
for dir in "$root/etc" "$root/etc/flatpak" "$root/etc/flatpak/remotes.d"; do
    [[ ! -L $dir ]] || { echo "Diretorio inesperado: $dir"; exit 1; }
done
mkdir -p "$root/etc/flatpak/remotes.d"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 120 \
    https://dl.flathub.org/repo/flathub.flatpakrepo -o "$tmp/flathub.flatpakrepo"
python3 - "$tmp/flathub.flatpakrepo" <<'CHECK'
import configparser,base64,sys
c=configparser.ConfigParser(interpolation=None); c.read(sys.argv[1]); r=c['Flatpak Repo']
assert r['Url'] in ('https://dl.flathub.org/repo/','https://dl.flathub.org/repo'), 'URL inesperada'
assert len(base64.b64decode(r['GPGKey'],validate=True))>100, 'Chave ausente ou invalida'
assert not r.get('Filter'), 'Catalogo inesperadamente filtrado'
CHECK
# Mecanismo nativo Flatpak, sem scripts pos-instalacao e sem desativar GPG.
install -m644 "$tmp/flathub.flatpakrepo" "$root/etc/flatpak/remotes.d/flathub.flatpakrepo"
sha256sum "$root/etc/flatpak/remotes.d/flathub.flatpakrepo"
echo FLATHUB_CONFIGURADO_STAGE4
