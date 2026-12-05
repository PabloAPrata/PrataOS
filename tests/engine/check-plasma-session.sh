#!/usr/bin/env bash
set -euo pipefail

[[ $# == 1 && $EUID == 0 ]]
account=$1
uid=$(id -u "$account")
home=$(getent passwd "$account" | cut -d: -f6)
if [[ $uid == 0 || ! -d $home || $(stat -c %u "$home") != "$uid" ]]; then
    printf 'Diretório pessoal indisponível ou com proprietário incorreto para %s.\n' "$account" >&2
    exit 1
fi
mount_root=$(findmnt -nro FSROOT --target "$home")
if [[ $mount_root != /@home ]]; then
    printf 'Diretório pessoal montado a partir de %s em vez de /@home.\n' "$mount_root" >&2
    exit 1
fi
systemctl is-active sddm.service

session=$(loginctl show-seat seat0 --property=ActiveSession --value)
if [[ -z $session ]]; then
    printf 'seat0 ainda não tem uma sessão ativa.\n' >&2
    loginctl list-sessions >&2
    exit 1
fi
details=$(loginctl show-session "$session" \
    --property=Name --property=Seat --property=Type --property=Class \
    --property=Active --property=Remote --property=Desktop --property=Service)
printf '%s\n' "$details"
for expected in "Name=$account" Seat=seat0 Type=wayland Class=user Active=yes Remote=no Desktop=KDE; do
    if ! grep -Fxq "$expected" <<< "$details"; then
        printf 'A sessão %s não apresenta %s.\n' "$session" "$expected" >&2
        exit 1
    fi
done
grep -Exq 'Service=sddm(-autologin)?' <<< "$details"
printf 'Diretório pessoal em @home, UID %s.\n' "$uid"
pgrep --list-name --euid "$uid" --exact kwin_wayland
pgrep --list-name --euid "$uid" --exact plasmashell
printf 'Sessão local do Plasma Wayland confirmada.\n'
