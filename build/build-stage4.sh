#!/usr/bin/env bash
set -euo pipefail
umask 022

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/build/polkit-fix.sh"
source "$project/build/boot-splash.sh"
source "$project/build/plasma-branding.sh"
base=/var/lib/gentoo-performance
source_root=${PRATA_SOURCE_ROOT:-$base/rootfs/zen3}
work=${PRATA_MEDIA_WORK:-$base/media}
profile=${PRATA_PROFILE:-core}
[[ $profile == core || $profile == full ]]
[[ $# == 1 && $1 =~ ^[0-9a-f]{40}$ && $EUID == 0 && $(hostname) == gentoo-builder ]]
project_commit=$1
prata_plasma_desktop_check_assets "$project"
[[ -x $source_root/usr/lib/systemd/systemd && -x $source_root/usr/bin/startplasma-wayland ]]
locked=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' "$project/manifests/gentoo-repository.lock")
read -r repo_commit _ < "$source_root/var/db/repos/gentoo/metadata/timestamp.commit"
[[ -n $locked && $locked == "$repo_commit" ]]
if findmnt -rn -o TARGET | grep "^$source_root/" >/dev/null; then
    echo 'Desmonte os pseudofilesystems do rootfs de build antes de empacotar.' >&2
    exit 1
fi

mkdir -p "$work/releases"
exec 9>"$work/stage4.lock"
flock -n 9
# Published releases are immutable; build a new revision in a fresh work directory.
for name in "gentoo-prata-${profile}-stage4.tar.zst" stage4.manifest installed-packages.txt stage4.sha256; do
    [[ ! -e $work/releases/$name && ! -L $work/releases/$name ]] || {
        echo "Release existente: $work/releases/$name; use PRATA_MEDIA_WORK novo." >&2
        exit 1
    }
done
stage=$(mktemp -d "$work/stage4.XXXXXX")
root=$stage/root
mkdir "$root"
cleanup() {
    for path in var/cache/distfiles dev sys proc; do
        if mountpoint -q "$root/$path"; then umount -R "$root/$path" || return; fi
    done
    rm -rf -- "$stage"
}
trap cleanup EXIT
rsync -aHAXx --numeric-ids \
    --exclude='/boot/*' --exclude='/home/*' --exclude='/root/*' \
    --exclude='/tmp/*' --exclude='/var/tmp/*' --exclude='/var/cache/*' --exclude='/var/log/*' \
    --exclude='/usr/lib/modules/*' --exclude='/var/lib/systemd/random-seed' \
    --exclude='/etc/machine-id' --exclude='/etc/ssh/ssh_host_*' \
    --exclude='/etc/portage/gnupg/*' \
    --exclude='/etc/NetworkManager/system-connections/*' --exclude='/var/lib/NetworkManager/*' \
    "$source_root/" "$root/"

if awk -F: '$3>=1000 && $3<65534 {found=1} END {exit !found}' "$root/etc/passwd"; then
    echo 'O rootfs de construção contém uma conta de usuário comum.' >&2
    exit 1
fi
install -m644 "$project/config/portage/make.conf" "$root/etc/portage/make.conf"
for file in flatpak gaming-devices kde; do
    install -m644 "$project/config/portage/package.use/$file" "$root/etc/portage/package.use/$file"
done
# C02.1 — full-complete package.use e políticas declarativas são exclusivas do perfil Full.
# Perfis Core e Recovery NÃO recebem full-complete (verificação: profile != core).
if [[ $profile == full ]]; then
    install -D -m644 "$project/config/portage/package.mask/prata-no-gamescope" "$root/etc/portage/package.mask/prata-no-gamescope"
    install -m644 "$project/config/portage/package.use/full-complete" "$root/etc/portage/package.use/full-complete"
    install -D -m644 "$project/config/services/prata-service-policy.txt" "$root/etc/prata/service-policy.txt"
    install -D -m644 "$project/config/kde/kded_device_automounterrc" "$root/etc/xdg/kded_device_automounterrc"
    install -D -m644 "$project/config/env.d/00-prata-editor.conf" "$root/etc/prata/editor.conf"
    install -D -m644 "$project/config/profile.d/bash-completion.sh" "$root/etc/profile.d/bash-completion.sh"
    install -D -m644 "$project/config/profile.d/00-prata-editor.sh" "$root/etc/profile.d/00-prata-editor.sh"
fi
install -D -m644 "$project/config/portage/package.accept_keywords/gaming-devices" \
    "$root/etc/portage/package.accept_keywords/gaming-devices"
install -D -m644 "$project/config/systemd/modules-load.d/steam-input.conf" \
    "$root/etc/modules-load.d/steam-input.conf"
install -D -m644 "$project/config/kde/prata-remove-unavailable-discover.js" \
    "$root/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/prata-remove-unavailable-discover.js"

mkdir -p "$root/var/cache/distfiles"
mount -t proc proc "$root/proc"
mount -t sysfs -o ro sysfs "$root/sys"
mount --rbind /dev "$root/dev"
mount --make-rslave "$root/dev"
mount --bind "$source_root/var/cache/distfiles" "$root/var/cache/distfiles"
rm -f -- "$root/etc/resolv.conf"
printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > "$root/etc/resolv.conf"
# Remover somente Gamescope da COPIA descartavel do Stage4; nunca do source_root.
if [[ $profile == full ]]; then
    if compgen -G "$root/var/db/pkg/gui-wm/gamescope-*" >/dev/null; then
        chroot "$root" emerge --deselect gui-wm/gamescope
        chroot "$root" emerge --pretend --depclean gui-wm/gamescope
        chroot "$root" emerge --ask=n --depclean gui-wm/gamescope
    fi
    if compgen -G "$root/var/db/pkg/gui-wm/gamescope-*" >/dev/null; then
        echo 'Gamescope ainda instalado; Full bloqueada.' >&2
        exit 1
    fi
fi
chroot "$root" env MAKEOPTS=-j8 emerge --getbinpkg=n --quiet-build=y --newuse \
    =sys-apps/flatpak-1.18.4 =games-util/game-device-udev-rules-20260625 media-libs/libcanberra \
    sys-fs/dosfstools sys-fs/exfatprogs
# Obrigatorio em Core e Full: formatacao e verificacao de FAT32/exFAT.
chroot "$root" /bin/bash -e -c '
    for tool in mkfs.fat fsck.fat mkfs.exfat fsck.exfat; do
        command -v "$tool" >/dev/null || { echo "Ferramenta ausente: $tool" >&2; exit 1; }
    done
'
# Installed Core and Full must carry the same theme as the initramfs.
prata_splash_policy "$project" "$root"
chroot "$root" env MAKEOPTS=-j8 emerge --getbinpkg=n --quiet-build=y --newuse \
    sys-boot/plymouth media-fonts/dejavu kde-plasma/aurorae
prata_splash_install_theme "$project" "$root"
prata_splash_check_root "$project" "$root"
prata_polkit_build "$project" "$root"
prata_plasma_branding_install "$project" "$root"
prata_plasma_desktop_install "$project" "$root"
chroot "$root" usermod -p '!' root

for path in var/cache/distfiles dev sys proc; do umount -R "$root/$path"; done
rm -f -- "$root/etc/resolv.conf" "$root/var/lib/dbus/machine-id"
ln -s /run/systemd/resolve/stub-resolv.conf "$root/etc/resolv.conf"
install -d "$root/var/lib/dbus"
ln -s /etc/machine-id "$root/var/lib/dbus/machine-id"
truncate -s0 "$root/etc/machine-id" "$root/etc/fstab"
printf '%s\n' gentoo-prata > "$root/etc/hostname"
rm -rf -- "$root/var/cache/binpkgs" "$root/var/log/portage" "$root/etc/portage/gnupg"
systemctl --root="$root" set-default graphical.target
# C02.1 — política de serviços (ver config/services/prata-service-policy.txt):
# Unidades de SISTEMA: NetworkManager (enable), bluetooth (available — enable), sshd (disable), udisks2 (on-demand — NÃO enable).
# bluetooth.service é habilitado apenas no perfil Full (Core/Recovery não são afetados).
systemctl --root="$root" enable sddm.service NetworkManager.service systemd-resolved.service
if [[ $profile == full ]]; then
    systemctl --root="$root" enable bluetooth.service
fi
systemctl --root="$root" disable sshd.service
# Unidades de USUÁRIO: pipewire.socket, pipewire-pulse.socket, wireplumber.service (enable); gamemoded (on-demand — NÃO enable).
systemctl --root="$root" --global enable pipewire.socket pipewire-pulse.socket wireplumber.service

manifest_dir=$root/usr/share/prata
install -d "$manifest_dir"
printf 'profile=%s\nproject=%s\ngentoo=%s\ncompiler=%s\n' \
    "$profile" "$project_commit" "$repo_commit" "$(gcc -dumpfullversion)" > "$manifest_dir/stage4.manifest"
find "$root/var/db/pkg" -mindepth 2 -maxdepth 2 -type d -printf '%P\n' |
    LC_ALL=C sort > "$manifest_dir/installed-packages.txt"
for file in make.conf package.use/flatpak package.use/gaming-devices package.use/kde; do
    printf '\n[%s]\n' "$file"
    cat "$root/etc/portage/$file"
done >> "$manifest_dir/stage4.manifest"
if [[ $profile == full ]]; then
    printf '\n[package.use/full-complete]\n' >> "$manifest_dir/stage4.manifest"
    cat "$root/etc/portage/package.use/full-complete" >> "$manifest_dir/stage4.manifest"
fi

printf '\n[polkit-fix.sha256]\n' >> "$manifest_dir/stage4.manifest"
cat "$manifest_dir/polkit-fix.sha256" >> "$manifest_dir/stage4.manifest"
(cd "$root" && sha256sum --strict -c usr/share/prata/polkit-fix.sha256)

archive=gentoo-prata-${profile}-stage4.tar.zst
tar --numeric-owner --acls --xattrs --xattrs-include='*' -C "$root" -cf - . |
    zstd -T4 -8 -q -o "$stage/$archive"
zstd -qt "$stage/$archive"
if [[ $profile == full ]]; then
    python3 "$project/tests/media/check-stage4.py" "$stage/$archive" --without-gamescope
else
    python3 "$project/tests/media/check-stage4.py" "$stage/$archive"
fi
cp "$manifest_dir/"{stage4.manifest,installed-packages.txt} "$work/releases/"
mv -f "$stage/$archive" "$work/releases/$archive"
(cd "$work/releases"; sha256sum "$archive" > stage4.sha256)
