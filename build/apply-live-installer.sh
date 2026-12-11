#!/usr/bin/env bash
set -euo pipefail
live=${1:?Informe a raiz Live}
[[ -d $live/etc && -f $live/etc/passwd ]]
printf 'prataos-live\n' > "$live/etc/hostname"
install -Dm755 installer/verify-target.sh "$live/usr/libexec/prata-verify-target"
install -Dm755 installer/verify-payload.sh "$live/usr/libexec/prata-verify-payload"
install -Dm755 installer/live-installer.sh "$live/usr/local/sbin/prata-live-installer"
install -Dm644 config/calamares/live/gdm.conf "$live/etc/gdm/custom.conf"
install -Dm644 config/calamares/live/prata-installer.desktop "$live/usr/share/applications/calamares.desktop"
rm -f -- "$live/usr/share/applications/gentoo-installer.desktop"
install -Dm644 config/calamares/branding/prataos/prataos.svg \
    "$live/usr/share/icons/hicolor/scalable/apps/prataos-installer.svg"
install -Dm644 config/calamares/live/org.prataos.live.installer.policy "$live/usr/share/polkit-1/actions/org.prataos.live.installer.policy"
install -Dm644 config/calamares/live/00-prata-live-installer.rules "$live/etc/polkit-1/rules.d/00-prata-live-installer.rules"
install -Dm644 config/calamares/settings.conf "$live/etc/calamares/settings.conf"
install -Dm644 -t "$live/etc/calamares/branding/prataos" config/calamares/branding/prataos/*
install -Dm644 -t "$live/etc/calamares/modules/" config/calamares/modules/*.conf
rm -f -- "$live/etc/calamares/modules/keyboard.conf"
install -d "$live/usr/lib/prata-calamares"
for module in prata-storage prata-keyboard; do
    install -Dm644 -t "$live/usr/lib/prata-calamares/$module" "installer/calamares/$module/"{main.py,module.desc}
done
[[ -f $live/usr/lib64/calamares/modules/unpackfsc/module.desc ]]
if ! grep -q '^live:' "$live/etc/passwd"; then
    bash build/personal-chroot.sh offline "$live" useradd -m -s /bin/bash live
fi
for tool in /usr/bin/{python3,zenity,gsettings}; do
    [[ -x $live$tool ]]
done
[[ -s $live/usr/share/xkeyboard-config-2/rules/evdev.xml || -s $live/usr/share/X11/xkb/rules/evdev.xml ]]
bash build/personal-chroot.sh offline "$live" bash -c 'command -v runuser sfdisk'

groups=$(bash build/personal-chroot.sh offline "$live" id -Gn live)
case " $groups " in
    *" wheel "*|*" sudo "*|*" disk "*|*" root "*) echo 'Conta Live em grupo administrativo.' >&2; exit 1 ;;
esac
bash build/personal-chroot.sh offline "$live" passwd -l live
