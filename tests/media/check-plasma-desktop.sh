#!/usr/bin/env bash
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$project/build/plasma-branding.sh"
for f in build/plasma-branding.sh build/build-stage4.sh build/build-qa-live.sh; do bash -n "$project/$f"; done
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
if prata_plasma_desktop_check_assets "$work"; then echo 'ERRO: aceitou assets ausentes.' >&2; exit 1; fi
v=$work/config/kde/vendor
mkdir -p "$v"
prata_plasma_desktop_check_assets "$project"
cp -a "$project/config/kde/vendor/." "$v/"
prata_plasma_desktop_check_assets "$work"
[[ ! -e $v/Yaru ]]
printf '\ncorrompido\n' >> "$v/Nothing/Nothingrc"
if prata_plasma_desktop_check_assets "$work"; then echo 'ERRO: aceitou hash incorreto.' >&2; exit 1; fi
cp "$project/config/kde/vendor/Nothing/Nothingrc" "$v/Nothing/Nothingrc"
ln -s /etc/passwd "$v/Nothing/escape"
if prata_plasma_desktop_check_assets "$work"; then echo 'ERRO: aceitou link externo.' >&2; exit 1; fi
rm "$v/Nothing/escape"
# Simulate rootfs installation without entering a real chroot.
root=$work/rootfs
mkdir -p "$root/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates" "$root/usr/bin" "$root/usr/lib64/qt6/plugins"
touch "$root/usr/bin/kwriteconfig6"
chmod +x "$root/usr/bin/kwriteconfig6"
chroot() { printf '%s\n' "$*" >> "$work/chroot.log"; }
for lib in org.kde.kwin.aurorae.v2 org.kde.kwin.aurorae; do
    touch "$root/usr/lib64/qt6/plugins/$lib.so"
    : > "$work/chroot.log"
    prata_plasma_desktop_install "$project" "$root"
    grep -Fx "$root /usr/bin/env HOME=/root /usr/bin/kwriteconfig6 --file /etc/xdg/kwinrc --group org.kde.kdecoration2 --key library $lib" "$work/chroot.log"
    grep -F -- '--key theme __aurorae__svg__Nothing' "$work/chroot.log"
    cmp "$v/Nothing/decoration.svg" "$root/usr/share/aurorae/themes/Nothing/decoration.svg"
    [[ ! -e $root/usr/share/icons/Yaru ]]
    rm "$root/usr/lib64/qt6/plugins/$lib.so"
done
if prata_plasma_desktop_install "$project" "$root"; then echo 'ERRO: aceitou motor ausente.' >&2; exit 1; fi
unset -f chroot
if command -v node >/dev/null; then
    node "$project/tests/media/check-plasma-desktop.js" "$project/config/kde/prata-panel-defaults.js"
else
    echo 'SKIP: Node.js ausente; nao e dependencia do PrataOS.'
fi
printf '%s\n' 'OK: assets reais, integridade, sintaxe e instalacao simulada (nao certifica renderizacao).'
