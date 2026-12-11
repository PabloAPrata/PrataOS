#!/usr/bin/env bash
# Install only public trust, with the ownership Portage actually uses.
set -euo pipefail
tree=${1:?Informe a árvore}
root=${run:?}/roots/$tree
enter() { bash build/personal-chroot.sh offline "$root" "$@"; }
policy=$(enter portageq envvar GPG_VERIFY_USER_DROP GPG_VERIFY_GROUP_DROP BINPKG_GPG_VERIFY_GPG_HOME)
mapfile -t settings <<< "$policy"
[[ ${#settings[@]} == 3 && ${settings[2]} == /etc/portage/gnupg ]]
uid=$(enter getent passwd "${settings[0]}" | cut -d: -f3)
gid=$(enter getent group "${settings[1]}" | cut -d: -f3)
[[ $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[1-9][0-9]*$ ]]
public=$run/inputs/binpkg-trust
trust=$root${settings[2]}
[[ ! -L $trust ]]
install -d -m700 -o "$uid" -g "$gid" "$trust"
(cd "$public"; sha256sum --strict -c ../binpkg-trust.sha256)
for file in pubring.gpg pubring.kbx trustdb.gpg; do
    [[ ! -L $trust/$file ]]
    [[ -f $public/$file ]] || continue
    install -m600 -o "$uid" -g "$gid" "$public/$file" "$trust/$file"
done
enter python3 -c '
import subprocess
import sys

uid, gid = map(int, sys.argv[1:3])
subprocess.run(
    ["gpg", "--homedir", sys.argv[3], "--batch", "--no-auto-check-trustdb",
     "--with-colons", "--list-keys"],
    user=uid, group=gid, extra_groups=[], check=True,
)
' "$uid" "$gid" "${settings[2]}" | awk -F: '$1=="pub" {found=1} END{exit !found}'

# Portage may update GPKG metadata even during --pretend. Apply profile
# migrations before authenticated files become visible in PKGDIR.
enter bash -euo pipefail -c '
    export PKGDIR
    PKGDIR=$(mktemp -d /run/prata-package-moves.XXXXXXXX)
    emerge --pretend --oneshot --nodeps --usepkg=n --getbinpkg=n --jobs=1 --color=n sys-apps/portage
'
