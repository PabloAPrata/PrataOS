#!/usr/bin/env bash
# Shared build helpers; sourcing does not modify the running system.
PRATA_SPLASH_ARGS='quiet splash loglevel=3 systemd.show_status=auto rd.systemd.show_status=auto vt.global_cursor_default=0'
PRATA_DIAGNOSTIC_ARGS='rd.plymouth=0 plymouth.enable=0 systemd.show_status=1 rd.systemd.show_status=1 loglevel=7 console=tty0 console=ttyS0,115200n8'

prata_splash_policy() {
    local project=$1 root=${2%/}
    install -Dm644 "$project/config/plymouth/package.use" "$root/etc/portage/package.use/prata-plymouth"
}

prata_splash_install_theme() {
    local project=$1 root=${2%/} file
    for file in prata.plymouth prata.script logo.svg logo.png track.png fill.png; do
        install -Dm644 "$project/config/plymouth/prata/$file" "$root/usr/share/plymouth/themes/prata/$file"
    done
    install -Dm644 "$project/config/plymouth/plymouthd.conf" "$root/etc/plymouth/plymouthd.conf"
}

prata_splash_check_root() {
    local project=$1 root=${2%/} file
    for file in prata.plymouth prata.script logo.png track.png fill.png; do
        cmp "$project/config/plymouth/prata/$file" "$root/usr/share/plymouth/themes/prata/$file" || return 1
    done
    cmp "$project/config/plymouth/plymouthd.conf" "$root/etc/plymouth/plymouthd.conf" || return 1
    chroot "${root:-/}" /bin/sh -ec '
        command -v plymouthd >/dev/null
        command -v plymouth >/dev/null
        test "$(plymouth-set-default-theme)" = prata
        test -s "$(plymouth --get-splash-plugin-path)/script.so"
    '
}

prata_splash_require_builder() {
    local project=$1
    if ! prata_splash_check_root "$project" /; then
        echo 'Plymouth/tema da Builder ausente ou diferente. Execute build/prepare-boot-splash.sh na Builder.' >&2
        return 1
    fi
}

# Only for a disposable Live root extracted by a build. Package installation is
# isolated in a mount namespace. Do not use this on a running or installed OS.
prata_splash_install_live() {
    local project=$1 root=$2
    [[ $EUID == 0 && $(hostname) == gentoo-builder && -d $root/etc/portage && $root != / ]] || return 1
    if ! chroot "$root" /bin/sh -ec 'command -v plymouthd >/dev/null && command -v plymouth >/dev/null'; then
        unshare --mount --propagation private bash -euo pipefail -s -- "$project" "$root" <<'LIVE_BUILD'
project=$1; root=$2
source "$project/build/boot-splash.sh"
repo=/var/db/repos/gentoo
locked=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' "$project/manifests/gentoo-repository.lock")
read -r actual _ < "$repo/metadata/timestamp.commit"
[[ -n $locked && $actual == "$locked" ]]
mkdir -p "$root$repo" "$root/dev" "$root/proc" "$root/sys"
mount --bind "$repo" "$root$repo"
mount -o remount,bind,ro "$root$repo"
mount -t proc -o nosuid,nodev,noexec proc "$root/proc"
mount -t sysfs -o ro,nosuid,nodev,noexec sysfs "$root/sys"
mount -t tmpfs -o mode=755 tmpfs "$root/dev"
for device in null zero random urandom; do
    touch "$root/dev/$device"
    mount --bind "/dev/$device" "$root/dev/$device"
done
# Temporary DNS and package config; no host secrets or device tree copied.
rm -f "$root/etc/resolv.conf"
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
prata_splash_policy "$project" "$root"
chroot "$root" env MAKEOPTS=-j8 emerge --getbinpkg=n --quiet-build=y --newuse --oneshot sys-boot/plymouth media-fonts/dejavu
rm -f "$root/etc/resolv.conf"
ln -s /run/systemd/resolve/stub-resolv.conf "$root/etc/resolv.conf"
LIVE_BUILD
    fi
    prata_splash_install_theme "$project" "$root"
    prata_splash_check_root "$project" "$root"
}

prata_splash_check_initramfs() {
    local image=$1 listing config path
    listing=$(lsinitrd "$image") || return 1
    lsinitrd -m "$image" | grep -Fx plymouth || return 1
    for path in prata.plymouth prata.script logo.png track.png fill.png; do
        grep -Fq "usr/share/plymouth/themes/prata/$path" <<< "$listing" || {
            echo "Tema incompleto no initramfs: $path" >&2; return 1;
        }
    done
    config=$(lsinitrd -f /etc/plymouth/plymouthd.conf "$image") || return 1
    grep -Fxq 'Theme=prata' <<< "$config" || return 1
    grep -Eq '/plymouth/script\.so([[:space:]]|$)' <<< "$listing" || return 1
}
