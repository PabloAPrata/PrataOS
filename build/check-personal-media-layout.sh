#!/usr/bin/env bash
set -euo pipefail
out=${run:?}/output
boot_policy=$(cat "$run/inputs/secure-boot")
for edition in live recovery; do
    iso="$out/prata-personal-$edition.iso"
    report="$run/logs/$edition-eltorito.txt"
    xorriso -indev "$iso" -report_el_torito plain > "$report" 2>&1
    if [[ $boot_policy == signed || $boot_policy == uefi ]]; then
        work=$run/media/secure-$edition
        xorriso -osirrox on -indev "$iso" -extract /boot/efi.img "$work/extracted-esp.img"
        xorriso -indev "$iso" -find /ventoy.dat -exec lsdl | grep -F ventoy.dat
        mcopy -i "$work/extracted-esp.img" ::/EFI/BOOT/BOOTX64.EFI "$work/extracted.efi"
        if [[ $boot_policy == signed || ( $edition == recovery && -f $run/inputs/sb-efi.pem ) ]]; then
            sbverify --cert "$run/inputs/sb-efi.pem" "$work/extracted.efi"
        fi
        cmp "$work/extracted.efi" "$work/BOOTX64.EFI"
        if [[ -f $work/refind.conf ]]; then
            for file in refind.conf prataos.efi; do
                mcopy -i "$work/extracted-esp.img" "::/EFI/BOOT/$file" "$work/extracted-$file"
            done
            cmp "$work/extracted-refind.conf" "$work/refind.conf"
            cmp "$work/extracted-prataos.efi" "$work/unsigned.efi"
        fi
    else
        grep -Eq 'El Torito boot img.*BIOS[[:space:]]+y' "$report"
    fi
    grep -Eq 'El Torito boot img.*UEFI[[:space:]]+y' "$report"
    xorriso -indev "$iso" -find /LiveOS/squashfs.img -exec lsdl | grep 'squashfs.img'
done
live_image="$run/media/live/LiveOS/squashfs.img"
if [[ $boot_policy == uefi ]]; then
    unsquashfs -cat "$live_image" usr/share/prata/verity-install >/dev/null
    ! unsquashfs -cat "$live_image" usr/share/prata/secure-install >/dev/null 2>&1
fi
unsquashfs -cat "$live_image" etc/hostname | grep -Fx prataos-live
for path in calamares.desktop gentoo-installer.desktop; do
    if [[ $path == calamares.desktop ]]; then
        unsquashfs -cat "$live_image" "usr/share/applications/$path" |
            cmp - config/calamares/live/prata-installer.desktop
    else
        if unsquashfs -cat "$live_image" "usr/share/applications/$path" >/dev/null 2>&1; then
            echo 'Atalho duplicado do instalador encontrado.' >&2
            exit 1
        fi
    fi
done
unsquashfs -cat "$live_image" etc/calamares/branding/prataos/branding.desc |
    cmp - config/calamares/branding/prataos/branding.desc
unsquashfs -cat "$live_image" etc/calamares/settings.conf | cmp - config/calamares/settings.conf
unsquashfs -cat "$live_image" usr/local/sbin/prata-live-installer | cmp - installer/live-installer.sh
unsquashfs -cat "$live_image" var/db/pkg/app-admin/calamares-3.4.2-r2/repository | grep -Fx prata-desktop
for helper in check-partition-plan configure-installed-boot; do
    unsquashfs -cat "$live_image" "usr/libexec/prata-$helper" | cmp - "installer/$helper.py"
done
unsquashfs -cat "$live_image" usr/libexec/prata-configure-gnome-keyboard |
    cmp - installer/configure-gnome-keyboard.sh
for hook in configure-boot; do
    unsquashfs -cat "$out/target.squashfs" "usr/libexec/prata-$hook" | cmp - "installer/$hook.sh"
done
unsquashfs -cat "$live_image" etc/locale.conf | cmp - config/locale/locale.conf
unsquashfs -cat "$live_image" usr/share/qt6/translations/qtbase_pt_BR.qm >/dev/null
unsquashfs -cat "$live_image" opt/firefox/browser/defaults/preferences/prata-spelling.js |
    cmp - config/locale/mozilla-spelling.js
unsquashfs -ll "$out/target.squashfs" > "$run/logs/target-list.txt"
list="$run/logs/target-list.txt"
for hook in configure-gnome-keyboard configure-boot; do
    grep -Eq "^-rwx[^[:space:]]*[[:space:]].*squashfs-root/usr/libexec/prata-$hook$" "$list"
done
mouse=90-prata-mouse.gschema.override
for image in "$live_image" "$out/target.squashfs"; do
    unsquashfs -cat "$image" "usr/share/glib-2.0/schemas/$mouse" | cmp - "config/desktop/$mouse"
done
unsquashfs -cat "$out/target.squashfs" etc/locale.conf | cmp - config/locale/locale.conf
unsquashfs -cat "$out/target.squashfs" etc/locale.gen | grep -Fx 'pt_BR.UTF-8 UTF-8'
for prefs in usr/lib64/firefox/browser/defaults/preferences usr/lib64/thunderbird/defaults/pref; do
    unsquashfs -cat "$out/target.squashfs" "$prefs/prata-spelling.js" |
        cmp - config/locale/mozilla-spelling.js
done
for path in usr/bin/{gnome-shell,firefox,htop,tree,loupe,file-roller,thunderbird,vlc,bitwarden-desktop-bin} \
    etc/skel/.XCompose etc/X11/xorg.conf.d/00-keyboard.conf \
    usr/share/locale/pt_BR/LC_MESSAGES/{gdm,gnome-shell,org.gnome.Decibels}.mo \
    usr/bin/org.gnome.Decibels usr/share/applications/org.gnome.Decibels.desktop \
    usr/share/{hunspell,myspell}/pt_BR.{aff,dic} \
    usr/share/glib-2.0/schemas/90-prata-keyboard.gschema.override; do
    grep -Fq "squashfs-root/$path" "$list"
done
grep -Eq '[[:space:]]squashfs-root/etc/systemd/system/bluetooth.target.wants/bluetooth.service -> ' "$list"
for atom in www-client/firefox app-portage/gentoolkit sys-apps/xdg-desktop-portal-{gnome,gtk}; do
    grep -Eq "[[:space:]]squashfs-root/var/db/pkg/$atom-[0-9][^/]*/SLOT$" "$list"
done
if grep -Eq '[[:space:]]squashfs-root/var/db/pkg/(www-client/firefox-bin|gnome-extra/gnome-software|app-editors/vscode)-[0-9][^/]*/SLOT$' "$list"; then
    echo 'Pacote excluído encontrado no destino Personal Performance.' >&2
    exit 1
fi
grep -Eq '[[:space:]]0 .* squashfs-root/etc/machine-id$' "$list"
! grep -Eq 'squashfs-root/(usr/bin/calamares|etc/ssh/ssh_host_[^/]+|home/live|var/lib/systemd/random-seed)$' "$list"
for version in "$run/kernel/"*.release; do
    release=$(cat "$version")
    grep -Fq "/boot/vmlinuz-$release" "$list"
    grep -Fq "/boot/initramfs-$release.img" "$list"
done
