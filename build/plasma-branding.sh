#!/usr/bin/env bash
# Source this helper only from build scripts; no action on the host desktop.
prata_plasma_branding_install() {
    local project=$1 root=$2 branding=$1/config/kde/branding
    local icon=usr/share/icons/hicolor/scalable/apps/prata-launcher-symbolic.svg
    local shell=usr/share/plasma/shells/org.kde.plasma.desktop
    local breeze=usr/share/sddm/themes/breeze
    [[ -n $root && $(realpath -e -- "$root") != / && -d $root/usr/share/icons/hicolor &&
       -d $root/$shell && -s $root/$breeze/theme.conf ]] || {
        echo 'Rootfs Plasma/hicolor/SDDM Breeze ausente ou invalido.' >&2
        return 1
    }
    (cd "$branding" && sha256sum --strict -c SHA256SUMS) || return 1
    install -Dm644 "$branding/prata-launcher-symbolic.svg" "$root/$icon" || return 1
    install -Dm644 "$branding/PrataOS-Xenon-2.png" "$root/usr/share/wallpapers/PrataOS-Xenon-2.png" || return 1
    install -Dm644 "$branding/prata-sddm.conf" "$root/usr/lib/sddm/sddm.conf.d/20-prata-branding.conf" || return 1
    install -m644 "$branding/breeze-theme.conf.user" "$root/$breeze/theme.conf.user" || return 1
    install -d "$root/$shell/contents/updates" || return 1
    install -m644 "$project/config/kde/"{prata-launcher-icon,prata-wallpaper-defaults}.js "$root/$shell/contents/updates/"
}

# External artwork is imported offline after review, never fetched or executed at build time.
prata_plasma_desktop_check_assets() {
    local vendor=$1/config/kde/vendor
    [[ -s $vendor/Nothing/metadata.desktop && -s $vendor/Nothing/Nothingrc &&
       ( -s $vendor/Nothing/decoration.svg || -s $vendor/Nothing/decoration.svgz ) &&
       -s $vendor/nothing-license.txt &&
       -s $vendor/SOURCES.md && -s $vendor/SHA256SUMS.nothing ]] || {
        echo 'Desktop: faltam assets Aurorae Nothing revisados ou licenca em config/kde/vendor.' >&2
        return 1
    }
    # The imported trees are data only. Reject special files and all symlinks.
    python3 - "$vendor" <<'PY' || return 1
import sys, hashlib, re
from pathlib import Path
root = Path(sys.argv[1]).resolve(strict=True)
for name in ('Nothing',):
    base = root / name
    if base.is_symlink() or not base.is_dir():
        raise SystemExit(f'Invalid asset root: {base}')
    for p in base.rglob('*'):
        if p.is_symlink():
            raise SystemExit(f'Invalid asset link: {p}')
        elif not (p.is_file() or p.is_dir()):
            raise SystemExit(f'Invalid asset type: {p}')
        elif p.is_file() and p.suffix.lower() not in ('.svg', '.svgz', '.desktop', '.txt', '.md', '.json', '.rc') and p.name != 'Nothingrc':
            raise SystemExit(f'Unexpected Nothing asset: {p}')
# Verify the complete imported file set, not paths supplied by an unchecked manifest.
expected = {str(p.relative_to(root)) for p in (root / 'Nothing').rglob('*') if p.is_file()}
expected.update(('nothing-license.txt', 'SOURCES.md'))
for name in ('nothing-license.txt', 'SOURCES.md', 'SHA256SUMS.nothing'):
    p = root / name
    if p.is_symlink() or not p.is_file():
        raise SystemExit(f'Invalid vendor metadata: {p}')
seen = set()
for line in (root / 'SHA256SUMS.nothing').read_text().splitlines():
    m = re.fullmatch(r'([0-9a-f]{64})  (.+)', line)
    if not m or m[2] not in expected or m[2] in seen:
        raise SystemExit('Invalid Nothing checksum manifest')
    if hashlib.sha256((root / m[2]).read_bytes()).hexdigest() != m[1]:
        raise SystemExit(f'Nothing checksum mismatch: {m[2]}')
    seen.add(m[2])
if seen != expected:
    raise SystemExit('Incomplete Nothing checksum manifest')
PY
}

prata_plasma_desktop_install() {
    local project=$1 root=$2 vendor=$1/config/kde/vendor
    local updates=usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates
    [[ -n $root && $(realpath -e -- "$root") != / && -d $root/$updates &&
       -x $root/usr/bin/kwriteconfig6 ]] || return 1
    prata_plasma_desktop_check_assets "$project" || return 1
    # Aurorae is installed via Portage in Stage4; never copy a plugin from another distro.
    local library
    if [[ -n $(find "$root/usr/lib64" -name org.kde.kwin.aurorae.v2.so -type f -print -quit) ]]; then
        library=org.kde.kwin.aurorae.v2
    elif [[ -n $(find "$root/usr/lib64" -name org.kde.kwin.aurorae.so -type f -print -quit) ]]; then
        library=org.kde.kwin.aurorae
    else
        echo 'Desktop: plugin Aurorae ausente no rootfs.' >&2; return 1
    fi
    install -D -m644 "$project/config/kde/prata-panel-defaults.js" "$root/$updates/prata-panel-defaults.js" || return 1
    install -d "$root/usr/share/aurorae/themes/Nothing" "$root/usr/share/doc/prata-desktop" "$root/etc/xdg" || return 1
    cp -a -- "$vendor/Nothing/." "$root/usr/share/aurorae/themes/Nothing/" || return 1
    install -m644 "$vendor/nothing-license.txt" "$vendor/SOURCES.md" "$vendor/SHA256SUMS.nothing" "$root/usr/share/doc/prata-desktop/" || return 1
    local -a kw=(chroot "$root" /usr/bin/env HOME=/root /usr/bin/kwriteconfig6)
    "${kw[@]}" --file /etc/xdg/kwinrc --group Windows --key BorderlessMaximizedWindows --type bool false || return 1
    "${kw[@]}" --file /etc/xdg/breezerc --group Windeco --key DrawBorderOnMaximizedWindows --type bool true || return 1
    "${kw[@]}" --file /etc/xdg/kwinrc --group org.kde.kdecoration2 --key library "$library" || return 1
    "${kw[@]}" --file /etc/xdg/kwinrc --group org.kde.kdecoration2 --key theme __aurorae__svg__Nothing || return 1
}
