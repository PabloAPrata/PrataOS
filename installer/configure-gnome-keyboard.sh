#!/usr/bin/env bash
set -euo pipefail

# Use the factory XKB layout or the replacement written by Calamares.
root=${1:-/}
config="$root/etc/X11/xorg.conf.d/00-keyboard.conf"
layouts=$(awk -F'"' '$2 == "XkbLayout" {print $4; exit}' "$config")
variants=$(awk -F'"' '$2 == "XkbVariant" {print $4; exit}' "$config")
option=$(awk -F'"' '$2 == "XkbOptions" {print $4; exit}' "$config")
if [[ ! $layouts =~ ^[[:alnum:]_-]+(,[[:alnum:]_-]+)?$ ||
      ! $variants =~ ^[[:alnum:]_-]*(,[[:alnum:]_-]*)?$ ||
      ! $option =~ ^(grp:[[:alnum:]_-]+)?$ ]]; then
    printf 'Layout ou variante XKB inválidos em %s\n' "$config" >&2
    exit 1
fi
schemas="$root/usr/share/glib-2.0/schemas"
primary=${variants%%,*}
{
    printf "[org.gnome.desktop.input-sources]\nsources=[('xkb', '%s%s')" "${layouts%%,*}" "${primary:++$primary}"
    if [[ $layouts == *,* ]]; then
        secondary=${variants#*,}
        printf ", ('xkb', '%s%s')" "${layouts#*,}" "${secondary:++$secondary}"
    fi
    printf ']\n'
    if [[ -n $option ]]; then
        printf "xkb-options=['%s']\n" "$option"
    fi
} > "$schemas/90-prata-keyboard.gschema.override"
glib-compile-schemas "$schemas"
