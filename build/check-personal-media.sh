#!/usr/bin/env bash
set -euo pipefail
out=${run:?}/output
(
    cd "$out"
    gpgv --keyring "$run/inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
    sha256sum --strict -c SHA256SUMS
)
for edition in live recovery; do
    iso="$out/prata-personal-$edition.iso"
    report="$run/logs/$edition-eltorito.txt"
    xorriso -indev "$iso" -report_el_torito plain > "$report" 2>&1
    grep -Eq 'El Torito boot img.*BIOS[[:space:]]+y' "$report"
    grep -Eq 'El Torito boot img.*UEFI[[:space:]]+y' "$report"
    xorriso -indev "$iso" -find /LiveOS/squashfs.img -exec lsdl | grep 'squashfs.img'
done
unsquashfs -ll "$out/target.squashfs" > "$run/logs/target-list.txt"
list="$run/logs/target-list.txt"
grep -q 'squashfs-root/usr/bin/gnome-shell$' "$list"
grep -Eq '[[:space:]]0 .* squashfs-root/etc/machine-id$' "$list"
! grep -Eq 'squashfs-root/(usr/bin/calamares|etc/ssh/ssh_host_[^/]+|home/live|var/lib/systemd/random-seed)$' "$list"
for version in "$run/kernel/"*.release; do
    release=$(cat "$version")
    grep -Fq "/boot/vmlinuz-$release" "$list"
    grep -Fq "/boot/initramfs-$release.img" "$list"
done
