#!/usr/bin/env bash
# Apply only release-authenticated GPKGs to the authenticated Live root.
set -euo pipefail
root=${run:?}/roots/live
[[ -d $root/etc/portage && ! -e $root/var/cache/binpkgs ]]
seed=${PRATA_INSTALLER_LIVE_SEED:?Informe o bundle assinado com o Calamares r2 e dependências da Live}
install -d "$root/var/db/repos"
cp -a overlays/prata-desktop "$root/var/db/repos/"
# Portage reads the public overlay with reduced privileges, even when the
# repository was cloned with a private umask on the signing station.
chmod -R a+rX,go-w -- "$root/var/db/repos/prata-desktop"
install -Dm644 config/portage/prata-desktop.conf "$root/etc/portage/repos.conf/prata-desktop.conf"
bash build/reuse-secure-binpkgs.sh live "$seed"
verify_home=''
if [[ -n ${PRATA_RECOVERED_ISOS:-} ]]; then
    verify_dir=$(mktemp -d "$root/var/tmp/prata-binpkg-trust.XXXXXXXX")
    trap 'rm -rf -- "$verify_dir"' EXIT
    verify_home=${verify_dir#"$root"}
    release_key=$(<"$run/inputs/release-key")
    bash build/personal-chroot.sh offline "$root" bash -euo pipefail -c '
        uid=$(portageq envvar GPG_VERIFY_USER_DROP)
        gid=$(portageq envvar GPG_VERIFY_GROUP_DROP)
        [[ -n $uid && -n $gid && $uid != root && $gid != root ]]
        chown "$uid:$gid" -- "$1"
        verify=(runuser -u "$uid" -g "$gid" -- gpg --no-options --no-autostart --batch --homedir "$1")
        "${verify[@]}" --import
        printf "%s:6:\n" "$2" | "${verify[@]}" --import-ownertrust
        "${verify[@]}" --check-trustdb
    ' bash "$verify_home" "$release_key" < "$run/inputs/release.gpg"
fi
bash build/index-personal-binpkgs.sh live "$verify_home"
opts=(--ignore-default-opts --oneshot --update --usepkgonly --getbinpkg=n --binpkg-respect-use=y
      --binpkg-changed-deps=y --autounmask=n --with-bdeps=n --jobs=1 --color=n)
atoms=(=app-admin/calamares-3.4.2-r2::prata-desktop sys-boot/efibootmgr)
emerge_live=(bash build/personal-chroot.sh offline "$root" env LC_ALL=C.UTF-8 bash -euo pipefail -c '
    if [[ -n $1 ]]; then
        export BINPKG_GPG_VERIFY_GPG_HOME="$1"
        export FEATURES="$FEATURES -binpkg-ignore-signature binpkg-request-signature"
    fi
    shift
    exec emerge "$@"
' bash "$verify_home")
"${emerge_live[@]}" "${opts[@]}" --pretend "${atoms[@]}" |
    tee "$run/logs/repack-live-packages.log"
"${emerge_live[@]}" "${opts[@]}" "${atoms[@]}"
(cd "$root/var/cache/binpkgs"; sha256sum --strict -c "$run/output/reused-live-binpkgs.txt")
mkdir -p "$run/package-cache/live"
mv -- "$root/var/cache/binpkgs" "$run/package-cache/live/"
