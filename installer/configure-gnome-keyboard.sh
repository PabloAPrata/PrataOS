#!/usr/bin/env bash
set -euo pipefail

# Use the factory XKB layout or the replacement written by Calamares.
root=${1:-/}
config="$root/etc/X11/xorg.conf.d/00-keyboard.conf"
layout=$(awk -F'"' '$2 == "XkbLayout" {print $4; exit}' "$config")
variant=$(awk -F'"' '$2 == "XkbVariant" {print $4; exit}' "$config")
if [[ ! $layout =~ ^[[:alnum:]_-]+$ || ! $variant =~ ^[[:alnum:]_-]*$ ]]; then
    printf 'Layout ou variante XKB inválidos em %s\n' "$config" >&2
    exit 1
fi
schemas="$root/usr/share/glib-2.0/schemas"
printf "[org.gnome.desktop.input-sources]\nsources=[('xkb', '%s%s')]\n" \
    "$layout" "${variant:++$variant}" > "$schemas/90-prata-keyboard.gschema.override"
glib-compile-schemas "$schemas"
