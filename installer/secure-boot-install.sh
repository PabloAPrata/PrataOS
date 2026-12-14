#!/usr/bin/env bash
set -euo pipefail
umask 077
files=/usr/share/prata/secure-boot
esp=/boot/efi
mountpoint -q "$esp"
[[ $(findmnt -nro FSTYPE --mountpoint "$esp") == vfat ]]
[[ $(findmnt -nro FSTYPE --target /) == btrfs ]]
if [[ -f $files/sb-efi.pem ]]; then
    command -v sbverify >/dev/null
    for image in k0 k3 refind; do
        sbverify --cert "$files/sb-efi.pem" "$files/$image.efi"
    done
else
    (cd "$files"; sha256sum --strict -c SHA256SUMS)
fi
install -Dm644 "$files/k0.efi" "$esp/EFI/PrataOS/k0.efi"
install -Dm644 "$files/k3.efi" "$esp/EFI/PrataOS/k3.efi"
install -Dm644 "$files/refind.efi" "$esp/EFI/BOOT/BOOTX64.EFI"
cat > "$esp/EFI/BOOT/refind.conf" <<'CONF'
timeout 5
default_selection "Windows Boot Manager"
scanfor manual
menuentry "PrataOS K3" {
    loader /EFI/PrataOS/k3.efi
}
menuentry "PrataOS K0 (Recovery)" {
    loader /EFI/PrataOS/k0.efi
}
menuentry "PrataOS K3 anterior" {
    loader /EFI/PrataOS/k3.efi.previous.efi
}
menuentry "PrataOS K0 anterior" {
    loader /EFI/PrataOS/k0.efi.previous.efi
}
CONF
# Windows may be absent during installation. Add its explicit stanza only after
# identifying its own ESP by PARTUUID and validating the direct firmware entry.
sync -f "$esp"
