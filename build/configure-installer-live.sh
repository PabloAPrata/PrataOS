#!/usr/bin/env bash
# Configure only an extracted QA Live rootfs, never the installed payload.
set -euo pipefail
[[ $# == 1 && $EUID == 0 ]] || { echo 'Uso: configure-installer-live.sh ROOTFS (root)' >&2; exit 1; }
root=$(realpath -e -- "$1")
[[ $root != / && -d $root && -f $root/etc/passwd && -f $root/usr/lib/systemd/system/prata-qa-engine.service && -x $root/usr/bin/prata-installer ]] || { echo 'Rootfs Live QA invalido' >&2; exit 1; }
# Refuse paths that would escape the extracted tree.
within_root() {
    [[ $(realpath -m -- "$root/$1") == "$root/$1" ]]
}
for path in etc/passwd etc/systemd/system etc/xdg/kscreenlockerrc usr/share/applications/org.prataos.Installer.desktop home/plasmaqa/.config/user-dirs.dirs home/plasmaqa/Desktop/org.prataos.Installer.desktop; do
    within_root "$path" || { echo "Caminho inesperado: $path" >&2; exit 1; }
done
read -r uid gid < <(awk -F: '$1=="plasmaqa" && $6=="/home/plasmaqa" {print $3, $4}' "$root/etc/passwd")
[[ $uid =~ ^[0-9]+$ && $gid =~ ^[0-9]+$ && $uid -ge 1000 && $gid -gt 0 ]]
# Keep system sleep disabled for the complete Live boot, not for the target OS.
systemctl --root="$root" mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
# KDE KConfig kiosk settings, scoped to the Live filesystem.
install -d -m755 "$root/etc/xdg" "$root/usr/share/applications"
write_new() {
    local dest=$1 tmp
    tmp=$(mktemp)
    cat > "$tmp"
    if [[ -e $dest ]]; then
        cmp -s "$tmp" "$dest" || { rm -f "$tmp"; echo "Arquivo existente difere: $dest" >&2; return 1; }
    else
        install -m644 "$tmp" "$dest"
    fi
    rm -f "$tmp"
}
write_new "$root/etc/xdg/kscreenlockerrc" <<'CONF'
[Daemon][$i]
Autolock=false
LockOnResume=false
CONF
write_new "$root/usr/share/applications/org.prataos.Installer.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Prata Installer
GenericName=System Installer
GenericName[pt_BR]=Instalador do sistema
Comment=Install PrataOS
Comment[pt_BR]=Instalar o PrataOS
Exec=/usr/bin/prata-installer --install
Icon=system-software-install
Terminal=false
Categories=System;
DESKTOP
install -d -m755 -o "$uid" -g "$gid" "$root/home/plasmaqa/.config" "$root/home/plasmaqa/Desktop"
# Explicit XDG Desktop directory; preserve other existing directory settings.
conf="$root/home/plasmaqa/.config/user-dirs.dirs"
if [[ -e $conf ]]; then
    if grep -q '^XDG_DESKTOP_DIR=' "$conf"; then
        grep -Fxq 'XDG_DESKTOP_DIR="$HOME/Desktop"' "$conf" || { echo 'Diretorio XDG Desktop diferente; revisar antes de continuar' >&2; exit 1; }
    else
        printf '\nXDG_DESKTOP_DIR="$HOME/Desktop"\n' >> "$conf"
    fi
else
    printf 'XDG_DESKTOP_DIR="$HOME/Desktop"\n' > "$conf"
fi
chown "$uid:$gid" "$conf"
chmod 644 "$conf"
install -m755 -o "$uid" -g "$gid" "$root/usr/share/applications/org.prataos.Installer.desktop" "$root/home/plasmaqa/Desktop/org.prataos.Installer.desktop"
echo 'Configuracao Live QA aplicada: suspensao, bloqueio automatico e atalhos.'
