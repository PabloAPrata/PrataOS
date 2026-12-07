#!/usr/bin/env bash
# Only for the isolated QA Live rootfs during ISO assembly, before Plasma starts.
set -euo pipefail
[[ $# == 1 && $EUID == 0 ]] || { echo 'Uso: configure-installer-keyboard.sh ROOTFS (root)' >&2; exit 1; }
root=$(realpath -e -- "$1")
[[ $root != / && -d $root && -f $root/etc/passwd && -f $root/usr/lib/systemd/system/prata-qa-engine.service && -x $root/usr/bin/prata-installer ]] || { echo 'Rootfs Live QA invalido' >&2; exit 1; }
for path in etc/passwd home/plasmaqa/.config/kxkbrc; do
    [[ $(realpath -m -- "$root/$path") == "$root/$path" ]] || { echo "Caminho inesperado: $path" >&2; exit 1; }
done
read -r uid gid < <(awk -F: '$1=="plasmaqa" && $6=="/home/plasmaqa" {print $3, $4}' "$root/etc/passwd")
[[ $uid =~ ^[0-9]+$ && $gid =~ ^[0-9]+$ && $uid -ge 1000 && $gid -gt 0 ]]
install -d -m755 -o "$uid" -g "$gid" "$root/home/plasmaqa/.config"
conf="$root/home/plasmaqa/.config/kxkbrc"
# Replace only this Live QA user's keyboard config, not the official payload.
# The order and display names are checked by the Installer over the session bus.
tmp=$(mktemp "$root/home/plasmaqa/.config/.kxkbrc.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
cat > "$tmp" <<'CONF'
[Layout]
Use=true
Model=pc105
LayoutList=br,us,us
VariantList=,,intl
DisplayNames=BR,US,INT
SwitchMode=Global
CONF
chown "$uid:$gid" "$tmp"
chmod 600 "$tmp"
mv -T -- "$tmp" "$conf"
echo 'Layouts Live QA configurados: ABNT2, EUA, EUA Internacional.'
