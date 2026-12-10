#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make iso}"
out=$run/output
live=$run/roots/live
rescue=$run/roots/recovery
release=$(cat "$run/kernel/k0.release")
key=$(cat "$run/inputs/release-key")
: "${RELEASE_GNUPGHOME:?Informe RELEASE_GNUPGHOME}"
secure=$(cat "$run/inputs/secure-boot")
if [[ $secure == off ]]; then
    creator=$(find /usr/share/catalyst -path '*/support/create-iso.sh' -type f -print -quit)
    [[ -f $creator ]] || { echo 'Helper create-iso.sh do Catalyst ausente'; exit 1; }
fi

install -d "$live/opt/prataos/payload"
payload=$live/opt/prataos/payload
cp --reflink=auto "$out/target.squashfs" "$payload/"
cp "$out/target.sha256" "$payload/SHA256SUMS"
gpg --batch --homedir "$RELEASE_GNUPGHOME" --local-user "$key" --detach-sign \
    -o "$payload/SHA256SUMS.sig" "$payload/SHA256SUMS"
install -Dm644 "$run/inputs/release.gpg" "$live/usr/share/prata/release.gpg"
bash installer/verify-payload.sh "$payload" "$live/usr/share/prata/release.gpg"
install -Dm755 installer/verify-target.sh "$live/usr/libexec/prata-verify-target"
install -Dm755 installer/verify-payload.sh "$live/usr/libexec/prata-verify-payload"
install -Dm755 installer/live-installer.sh "$live/usr/local/sbin/prata-live-installer"
install -Dm644 config/calamares/live/gdm.conf "$live/etc/gdm/custom.conf"
install -Dm644 config/calamares/live/prata-installer.desktop "$live/usr/share/applications/calamares.desktop"
install -Dm644 config/calamares/live/org.prataos.live.installer.policy "$live/usr/share/polkit-1/actions/org.prataos.live.installer.policy"
install -Dm644 config/calamares/live/00-prata-live-installer.rules "$live/etc/polkit-1/rules.d/00-prata-live-installer.rules"
install -Dm644 config/calamares/settings.conf "$live/etc/calamares/settings.conf"
install -m644 config/calamares/modules/*.conf "$live/etc/calamares/modules/"
install -d "$live/usr/lib/prata-calamares"
cp -a installer/calamares/prata-storage "$live/usr/lib/prata-calamares/"
[[ -f $live/usr/lib64/calamares/modules/unpackfsc/module.desc ]]
bash build/personal-chroot.sh offline "$live" useradd -m -s /bin/bash live
bash build/personal-chroot.sh offline "$live" passwd -l live
systemctl --root="$rescue" set-default multi-user.target
install -d "$rescue/etc/systemd/system/getty@tty1.service.d"
cat > "$rescue/etc/systemd/system/getty@tty1.service.d/rescue.conf" <<'CONF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
CONF
if [[ $secure == signed ]]; then
    install -Dm644 /dev/null "$live/usr/share/prata/secure-install"
    install -m644 "$run/inputs/sb-efi.pem" "$out/secure-boot-db.pem"
fi
for edition in live recovery; do
    if [[ $secure == signed ]]; then
        bash build/secure-boot-media.sh "$edition"
        continue
    fi
    root=$run/roots/$edition
    label=PRATA_${edition^^}
    tree=$run/media/$edition
    install -d "$tree/boot/grub" "$tree/LiveOS"
    install -m644 "$root/boot/vmlinuz-$release" "$tree/boot/vmlinuz"
    bash build/personal-chroot.sh offline "$root" dracut --force --no-hostonly --no-hostonly-cmdline \
        --early-microcode --compress zstd --add 'dmsquash-live btrfs' \
        --add-drivers 'isofs squashfs loop overlay sr_mod ahci usb-storage uas xhci_pci' \
        --kver "$release" /boot/prata-live-initramfs.img
    install -m644 "$root/boot/prata-live-initramfs.img" "$tree/boot/initramfs.img"
    rm -f "$root/boot/prata-live-initramfs.img"
    cat > "$tree/boot/grub/grub.cfg" <<CONF
set default=0
set timeout=5
menuentry 'PrataOS $edition (K0)' {
    search --no-floppy --label $label --set=root
    linux /boot/vmlinuz root=live:CDLABEL=$label rd.live.image rd.live.overlay.overlayfs=1 ro
    initrd /boot/initramfs.img
}
menuentry 'PrataOS $edition (diagnóstico)' {
    search --no-floppy --label $label --set=root
    linux /boot/vmlinuz root=live:CDLABEL=$label rd.live.image rd.live.overlay.overlayfs=1 ro rd.debug loglevel=7 systemd.unit=multi-user.target
    initrd /boot/initramfs.img
}
CONF
    grub-script-check "$tree/boot/grub/grub.cfg"
    mksquashfs "$root" "$tree/LiveOS/squashfs.img" -noappend -comp zstd -processors 4
    env clst_shdir="$(dirname "$(dirname "$creator")")" clst_hostarch=amd64 \
        clst_target_path="$tree" clst_iso_volume_id="$label" \
        bash "$creator" "$out/prata-personal-$edition.iso"
done
(
    cd "$out"
    find . -type f ! -name SHA256SUMS ! -name SHA256SUMS.sig -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
    gpg --batch --homedir "$RELEASE_GNUPGHOME" --local-user "$key" --detach-sign -o SHA256SUMS.sig SHA256SUMS
    gpgv --keyring "$run/inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
)
