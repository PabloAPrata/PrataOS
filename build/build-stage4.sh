#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make stage4}"
target=$run/roots/target
output=$run/output
install -Dm755 installer/configure-boot.sh "$target/usr/libexec/prata-configure-boot"
install -Dm755 installer/configure-gnome-keyboard.sh "$target/usr/libexec/prata-configure-gnome-keyboard"
install -Dm755 apps/prata-gaming-mode/prata-game "$target/usr/bin/prata-game"
install -Dm644 config/systemd/user/prata-game.service "$target/usr/lib/systemd/user/prata-game.service"
install -Dm644 config/dracut/10-prata.conf "$target/etc/dracut.conf.d/10-prata.conf"
mkdir -p "$target/etc/default"
grub=$target/etc/default/grub
touch "$grub"
if ! cmp -s config/boot/10-prata-grub.cfg <(tail -n "$(wc -l < config/boot/10-prata-grub.cfg)" "$grub"); then
    cat config/boot/10-prata-grub.cfg >> "$grub"
fi
install -Dm644 config/network/NetworkManager.conf "$target/etc/NetworkManager/conf.d/10-resolved.conf"
install -Dm644 config/systemd/journal.conf "$target/etc/systemd/journald.conf.d/10-limits.conf"
install -Dm644 "$run/kernel/k0.release" "$target/usr/share/prata/k0.release"
install -Dm644 "$run/kernel/k3.release" "$target/usr/share/prata/k3.release"
for tree in target live recovery; do
    root=$run/roots/$tree
    rm -f -- "$root/etc/machine-id" "$root/var/lib/dbus/machine-id" \
        "$root/var/lib/systemd/random-seed" "$root/etc/ssh"/ssh_host_* "$root/etc/resolv.conf"
    install -m644 /dev/null "$root/etc/machine-id"
    mkdir -p "$root/var/lib/dbus"
    ln -s /etc/machine-id "$root/var/lib/dbus/machine-id"
    ln -s /run/systemd/resolve/stub-resolv.conf "$root/etc/resolv.conf"
    mkdir -p "$root/boot" "$root/usr/lib/modules"
    systemctl --root="$root" enable systemd-resolved.service
    systemctl --root="$root" enable systemd-timesyncd.service
    systemctl --root="$root" is-enabled --quiet systemd-timesyncd.service
    install -Dm644 config/locale/locale.conf "$root/etc/locale.conf"
    touch "$root/etc/locale.gen"
    sed -i -E '/^[[:space:]]*#?[[:space:]]*pt_BR\.UTF-8[[:space:]]/d' "$root/etc/locale.gen"
    printf 'pt_BR.UTF-8 UTF-8\n' >> "$root/etc/locale.gen"
    ln -sfn /usr/share/zoneinfo/America/Sao_Paulo "$root/etc/localtime"
    bash build/personal-chroot.sh offline "$root" bash -s < build/stage4-localedef.sh
done
for tree in target live recovery; do
    bash build/personal-chroot.sh offline "$run/roots/$tree" bash -s -- --verify < build/stage4-localedef.sh
done
for tree in target live; do
    root=$run/roots/$tree
    systemctl --root="$root" set-default graphical.target
    systemctl --root="$root" enable gdm.service NetworkManager.service bluetooth.service
    systemctl --root="$root" is-enabled --quiet bluetooth.service
    install -Dm644 config/keyboard/00-keyboard.conf "$root/etc/X11/xorg.conf.d/00-keyboard.conf"
    install -Dm644 config/keyboard/XCompose "$root/etc/skel/.XCompose"
    install -Dm644 config/keyboard/XCompose "$root/var/lib/gdm/.XCompose"
    install -Dm644 config/desktop/90-prata-mouse.gschema.override \
        "$root/usr/share/glib-2.0/schemas/90-prata-mouse.gschema.override"
    bash installer/configure-gnome-keyboard.sh "$root"
done
for prefs in "$target/usr/lib64/firefox/browser/defaults/preferences" \
    "$target/usr/lib64/thunderbird/defaults/pref" \
    "$run/roots/live/opt/firefox/browser/defaults/preferences"; do
    install -m644 config/locale/mozilla-spelling.js "$prefs/prata-spelling.js"
done
if awk -F: '$3>=1000 && $3<65534 {found=1} END{exit !found}' "$target/etc/passwd"; then
    echo 'Conta de usuário inesperada no Stage 4.'
    exit 1
fi
bash build/personal-chroot.sh offline "$target" usermod -L root
systemctl --root="$target" disable sshd.service
: > "$target/etc/fstab"
printf 'prataos\n' > "$target/etc/hostname"
printf '%%wheel ALL=(ALL:ALL) ALL\n' | install -Dm440 /dev/stdin "$target/etc/sudoers.d/10-prata-wheel"
bash build/personal-chroot.sh offline "$target" visudo -cf /etc/sudoers

for name in k0 k3; do
    read -r release < "$run/kernel/$name.release"
    bash build/personal-dracut.sh "$target" --force --no-hostonly \
        --no-hostonly-cmdline --early-microcode --compress zstd --add btrfs \
        --kver "$release" "/boot/initramfs-$release.img"
    lsinitrd "$target/boot/initramfs-$release.img" > "$output/$name-initramfs.list"
    grep -Fq 'kernel/x86/microcode/AuthenticAMD.bin' "$output/$name-initramfs.list"
done
if [[ $(cat "$run/inputs/secure-boot") == signed ]]; then
    install -Dm755 installer/secure-boot-install.sh "$target/usr/libexec/prata-secure-boot-install"
    bash build/secure-boot-stage.sh
fi
release=$(cat "$run/kernel/k3.release")
install -m644 "$target/boot/initramfs-$release.img" "$run/kernel/payload/boot/"
cp "$output/kernel.txt" "$run/kernel/payload/manifest"
(cd "$run/kernel/payload"; find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
tar -C "$run/kernel/payload" -cf - . | zstd -T2 -o "$output/k3.tar.zst"

mv "$target/var/cache/binpkgs" "$output/binpkgs"
for tree in target live recovery; do
    root=$run/roots/$tree
    for path in var/cache/distfiles var/cache/binpkgs var/cache/binhost var/cache/binpkgs-target var/tmp/portage var/lib/portage/elog etc/portage/gnupg; do
        [[ -d $root/$path ]] || continue
        [[ -d $run/package-cache/$tree ]] || mkdir -p "$run/package-cache/$tree"
        mv "$root/$path" "$run/package-cache/$tree/${path##*/}"
    done
done
tar --numeric-owner --acls --xattrs --xattrs-include='*' -C "$target" -cf - . |
    zstd -T2 -o "$output/prata-personal-stage4.tar.zst"
mksquashfs "$target" "$output/target.squashfs" -noappend -comp zstd -processors 4
(cd "$output"; sha256sum target.squashfs > target.sha256)
{
    printf 'commit=%s\nsnapshot=' "$COMMIT"
    awk -F= '$1=="snapshot_commit" {print $2}' manifests/gentoo-repository.lock
    cat "$output/kernel.txt"
    cat "$target/etc/prata-profile" "$target/etc/portage/make.conf"
} > "$output/build.txt"
cp "$run/inputs/SHA256SUMS" "$output/inputs.sha256"
install -m644 "$run/inputs/host-tools.txt" "$output/host-tools.txt"
if [[ -f $run/inputs/distfiles.sha256 ]]; then
    install -m644 "$run/inputs/distfiles.sha256" "$output/input-distfiles.sha256"
fi
