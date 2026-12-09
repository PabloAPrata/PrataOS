#!/usr/bin/env bash
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$project/build/plasma-branding.sh"
for script in build/plasma-branding.sh build/build-stage4.sh build/build-qa-live.sh; do
    bash -n "$project/$script"
done
python3 - "$project" <<'PY'
import sys, xml.etree.ElementTree as ET
from pathlib import Path
p = Path(sys.argv[1]) / 'config/kde/branding'
ns = {'s': 'http://www.w3.org/2000/svg'}
black, white, symbolic = [ET.parse(p / f).getroot() for f in ('logo-preta.svg','logo-branca.svg','prata-launcher-symbolic.svg')]
paths = [root.find('.//s:path', ns) for root in (black, white, symbolic)]
assert paths[0].get('d') == paths[1].get('d') == paths[2].get('d')
assert '#000000' in black.find('.//s:style',ns).text
assert '#ffffff' in white.find('.//s:style',ns).text
assert paths[2].get('class') == 'ColorScheme-Text' and paths[2].get('fill') == 'currentColor'
assert symbolic.find('.//s:style',ns).get('id') == 'current-color-scheme'
assert symbolic.get('width') == symbolic.get('height')
print('OK: SVG simbolico e geometria original.')
PY
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
if prata_plasma_branding_install "$project" "$root"; then
    echo 'ERRO: rootfs sem Plasma aceito.' >&2; exit 1
fi
mkdir -p "$root/usr/share/icons/hicolor" "$root/usr/share/plasma/shells/org.kde.plasma.desktop" \
    "$root/usr/share/sddm/themes/breeze"
breeze=$root/usr/share/sddm/themes/breeze
printf '[General]\ntype=image\nbackground=default.png\n' > "$breeze/theme.conf"
cp "$breeze/theme.conf" "$root/breeze-original.conf"
prata_plasma_branding_install "$project" "$root"
prata_plasma_branding_install "$project" "$root"
[[ -s $root/usr/share/icons/hicolor/scalable/apps/prata-launcher-symbolic.svg ]]
updates=$root/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates
cmp "$project/config/kde/prata-launcher-icon.js" "$updates/prata-launcher-icon.js"
cmp "$project/config/kde/prata-wallpaper-defaults.js" "$updates/prata-wallpaper-defaults.js"
cmp "$root/breeze-original.conf" "$breeze/theme.conf"
grep -Fx 'Current=breeze' "$root/usr/lib/sddm/sddm.conf.d/20-prata-branding.conf"
grep -Fx 'type=image' "$breeze/theme.conf.user"
grep -Fx 'background=/usr/share/wallpapers/PrataOS-Xenon-2.png' "$breeze/theme.conf.user"
cmp "$project/config/kde/branding/PrataOS-Xenon-2.png" "$root/usr/share/wallpapers/PrataOS-Xenon-2.png"
if command -v node >/dev/null; then
    node "$project/tests/media/check-plasma-branding.js" "$updates/prata-launcher-icon.js" "$updates/prata-wallpaper-defaults.js"
else
    echo 'SKIP: teste JS simulado (Node.js ausente; nao e dependencia do sistema).'
fi
printf '%s\n' 'OK: sintaxe e instalacao em rootfs simulado.'
