#!/usr/bin/env bash
set -euo pipefail
# Build an ESP tree in a new, ordinary directory for VM review.
out=$(realpath -m -- "${1:?Informe um diretório de saída novo}")
kernels=$(realpath -e -- "${2:?Informe o diretório de kernels e initramfs}")
uuid=${3:?Informe o UUID Btrfs do destino de teste}
shift 3
[[ $uuid =~ ^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$ ]]
[[ $# -ge 2 ]]
for release; do
    [[ $release =~ ^[[:alnum:]._-]+$ && -f $kernels/vmlinuz-$release && -f $kernels/initramfs-$release.img ]]
done
mkdir -- "$out"
install -d "$out/EFI/PrataOS" "$out/loader/entries"
install -m644 /usr/lib/systemd/boot/efi/systemd-bootx64.efi "$out/EFI/PrataOS/systemd-bootx64.efi"
printf 'default prata-%s.conf\ntimeout 5\neditor no\n' "$1" > "$out/loader/loader.conf"
for release; do
    install -Dm644 "$kernels/vmlinuz-$release" "$out/EFI/PrataOS/vmlinuz-$release"
    install -Dm644 "$kernels/initramfs-$release.img" "$out/EFI/PrataOS/initramfs-$release.img"
    cat > "$out/loader/entries/prata-$release.conf" <<CONF
title PrataOS $release
linux /EFI/PrataOS/vmlinuz-$release
initrd /EFI/PrataOS/initramfs-$release.img
options root=UUID=$uuid rootflags=subvol=@ ro
CONF
done
du -sh "$out"
