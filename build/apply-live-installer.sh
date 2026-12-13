#!/usr/bin/env bash
set -euo pipefail
live=${1:?Informe a raiz Live}
[[ -d $live/etc && -f $live/etc/passwd ]]
printf 'prataos-live\n' > "$live/etc/hostname"
install -Dm755 installer/verify-target.sh "$live/usr/libexec/prata-verify-target"
install -Dm755 installer/verify-payload.sh "$live/usr/libexec/prata-verify-payload"
install -Dm755 installer/configure-gnome-keyboard.sh "$live/usr/libexec/prata-configure-gnome-keyboard"
install -Dm755 installer/check-partition-plan.py "$live/usr/libexec/prata-check-partition-plan"
install -Dm755 installer/configure-installed-boot.py "$live/usr/libexec/prata-configure-installed-boot"
install -Dm755 installer/live-installer.sh "$live/usr/local/sbin/prata-live-installer"
install -Dm644 config/calamares/live/gdm.conf "$live/etc/gdm/custom.conf"
install -Dm644 config/calamares/live/prata-installer.desktop "$live/usr/share/applications/calamares.desktop"
rm -f -- "$live/usr/share/applications/gentoo-installer.desktop"
# Repacking older signed candidates can leave unused copies of these two jobs.
for module in prata-storage prata-keyboard; do
    rm -f -- "$live/usr/lib/prata-calamares/$module/"{main.py,module.desc}
done
install -Dm644 config/calamares/branding/prataos/prataos.svg \
    "$live/usr/share/icons/hicolor/scalable/apps/prataos-installer.svg"
install -Dm644 config/calamares/live/org.prataos.live.installer.policy "$live/usr/share/polkit-1/actions/org.prataos.live.installer.policy"
install -Dm644 config/calamares/live/00-prata-live-installer.rules "$live/etc/polkit-1/rules.d/00-prata-live-installer.rules"
install -Dm644 config/calamares/settings.conf "$live/etc/calamares/settings.conf"
install -Dm644 -t "$live/etc/calamares/branding/prataos" config/calamares/branding/prataos/*
install -Dm644 -t "$live/etc/calamares/modules/" config/calamares/modules/*.conf
for module in partition keyboard unpackfsc; do
    [[ -f $live/usr/lib64/calamares/modules/$module/module.desc ]]
done
[[ -f $live/var/db/pkg/app-admin/calamares-3.4.2-r2/SLOT ]]
[[ $(<"$live/var/db/pkg/app-admin/calamares-3.4.2-r2/repository") == prata-desktop ]]
if ! grep -q '^live:' "$live/etc/passwd"; then
    bash build/personal-chroot.sh offline "$live" useradd -m -s /bin/bash live
fi
for tool in /usr/bin/{python3,gsettings}; do
    [[ -x $live$tool ]]
done
[[ -s $live/usr/share/xkeyboard-config-2/rules/evdev.xml || -s $live/usr/share/X11/xkb/rules/evdev.xml ]]
bash build/personal-chroot.sh offline "$live" bash -ec 'for tool in lsblk sfdisk wipefs dmsetup efibootmgr; do command -v "$tool"; done'
if ! bash build/personal-chroot.sh offline "$live" \
    env PATH=/usr/libexec/prata-installer-tools:/usr/sbin:/usr/bin:/sbin:/bin \
    unsquashfs -processors 1 -cat /opt/prataos/payload/target.squashfs etc/locale.gen >/dev/null; then
    echo 'A Live não conseguiu ler o Target com o unsquashfs usado pelo Calamares.' >&2
    exit 1
fi

groups=$(bash build/personal-chroot.sh offline "$live" id -Gn live)
case " $groups " in
    *" wheel "*|*" sudo "*|*" disk "*|*" root "*) echo 'Conta Live em grupo administrativo.' >&2; exit 1 ;;
esac
bash build/personal-chroot.sh offline "$live" passwd -l live
