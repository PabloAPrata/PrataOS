#!/usr/bin/env bash
set -euo pipefail
umask 022

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/build/boot-splash.sh"
base=/var/lib/gentoo-performance
work=${PRATA_MEDIA_WORK:-$base/media}
release=${PRATA_MEDIA_RELEASE:-$work/releases}
kernels=${PRATA_KERNEL_WORK:-$base/kernel}/releases
kernel_manifest=${PRATA_KERNEL_MANIFEST:-$project/manifests/fase-04-kernels-sha256.txt}
seed=$base/sources/stage3-amd64-systemd-20261129T170102Z.tar.xz
nvidia=${PRATA_NVIDIA_WORK:-$base/nvidia-k2}/nvidia-k2-595.112.07.tar
nvidia_manifest=${PRATA_NVIDIA_MANIFEST:-$project/manifests/fase-05-nvidia-k2-sha256.txt}
k0_release=6.18.65-gentoo-dist-bin
profile=${PRATA_PROFILE:-core}
[[ $profile == core || $profile == full ]]
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
prata_splash_require_builder "$project"
exec 9>/var/lib/gentoo-performance/media.lock
flock -n 9 || { echo 'Outro build de mídia em andamento.' >&2; exit 1; }
for name in SHA256SUMS {core,full,recovery}.eltorito gentoo-performance-{core,full,recovery}-amd64.iso; do
    [[ ! -e $release/$name && ! -L $release/$name ]] || {
        echo "Mídia existente: $release/$name. Use um diretório de release novo." >&2
        exit 1
    }
done
for cmd in catalyst grub-mkrescue xorriso mksquashfs dracut zstd dmsetup; do command -v "$cmd" >/dev/null; done
catalyst_create=$(find /usr/share/catalyst -type f -path '*/support/create-iso.sh' -print -quit)
[[ -s $catalyst_create ]]
stage=$(mktemp -d "$work/media.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
live=$stage/live-root
mkdir -p "$live" "$stage/k0" "$stage/dracut.conf.d" "$stage/output"

for name in k0 k1; do
    awk -v name="artifacts/kernels/$name.tar.zst" -v path="$kernels/$name.tar.zst" \
        '$2==name { print $1 "  " path; found=1 } END { exit !found }' \
        "$kernel_manifest" | sha256sum --strict -c -
done
awk -v name="artifacts/nvidia-k2/$(basename "$nvidia")" -v path="$nvidia" \
    '$2==name { print $1 "  " path; found=1 } END { exit !found }' "$nvidia_manifest" |
    sha256sum --strict -c -
(cd "$release"; sha256sum --strict -c stage4.sha256)
# Require the new Stage4 and initramfs for both installed kernels before ISO publication.
check_args=()
if [[ $profile == full ]]; then check_args+=(--without-gamescope); fi
python3 "$project/tests/media/check-stage4.py" "$release/gentoo-prata-${profile}-stage4.tar.zst" "${check_args[@]}"
zstd -qdc "$kernels/k1.tar.zst" | tar -xOf - ./boot/initramfs.img > "$stage/k1-initramfs.img"
prata_splash_check_initramfs "$project" "$stage/k1-initramfs.img"
tar -xOf "$nvidia" nvidia-k2/k2-nvidia.tar.zst | zstd -qdc | tar -xOf - ./boot/initramfs.img > "$stage/k2-initramfs.img"
prata_splash_check_initramfs "$project" "$stage/k2-initramfs.img"
tar -xOf "$nvidia" nvidia-k2/install-kernel.sh | cmp - "$project/build/install-kernel.sh"
gpg --batch --homedir "$base/keyring" --verify "$seed.asc" "$seed"
tar --numeric-owner --xattrs --xattrs-include='*' -xpf "$seed" -C "$live"
prata_splash_install_live "$project" "$live"
zstd -qdc "$kernels/k0.tar.zst" | tar -xf - -C "$stage/k0"
(cd "$stage/k0"; sha256sum --strict -c SHA256SUMS)
cp -a "$stage/k0/usr/lib/modules" "$live/usr/lib/"

tool_manifest=$live/usr/share/prata/live-tools.sha256
install -d "$(dirname "$tool_manifest")"
for tool in sgdisk mkfs.fat mkfs.btrfs btrfs rsync zstd cryptsetup efibootmgr; do
    binary=$(command -v "$tool")
    install -Dm755 "$binary" "$live/usr/bin/$tool"
    ld_info=$(LC_ALL=C ldd "$binary")
    [[ $ld_info != *"not found"* ]]
    while IFS= read -r lib; do
        case "$lib" in /lib64/*|/lib/*) dest=/usr$lib ;; /usr/lib64/*|/usr/lib/*) dest=$lib ;; *) exit 1 ;; esac
        if [[ ! -e $live$dest ]]; then install -Dm755 "$lib" "$live$dest"; fi
    done < <(awk '$2=="=>" && $3~/^\// {print $3} $1~/^\// {print $1}' <<< "$ld_info")
    (cd "$live"; sha256sum "usr/bin/$tool") >> "$tool_manifest"
    chroot "$live" env LC_ALL=C ldd "/usr/bin/$tool" | awk '/not found/ {print; failed=1} END {exit failed}'
done
install -Dm644 /usr/lib/systemd/boot/efi/systemd-bootx64.efi \
    "$live/usr/lib/systemd/boot/efi/systemd-bootx64.efi"
install -d "$live/usr/lib/prata-installer" "$live/usr/local/sbin"
install -m755 "$project/installer/"{install-core,storage-layout,storage-recovery}.sh "$live/usr/lib/prata-installer/"
install -m644 "$project/installer/core-payload.sh" "$live/usr/lib/prata-installer/"
install -m755 "$project/build/install-kernel.sh" "$live/usr/lib/prata-installer/"
ln -s /usr/lib/prata-installer/install-core.sh "$live/usr/local/sbin/prata-install"
ln -s /usr/lib/prata-installer/storage-recovery.sh "$live/usr/local/sbin/prata-recovery"
ln -s /usr/lib/prata-installer/storage-layout.sh "$live/usr/local/sbin/prata-storage-plan"
printf 'prata-live\n' > "$live/etc/hostname"
rm -f "$live/etc/machine-id" "$live/var/lib/dbus/machine-id" "$live/var/lib/systemd/random-seed"
truncate -s0 "$live/etc/machine-id"
install -d "$live/var/lib/dbus"
ln -s /etc/machine-id "$live/var/lib/dbus/machine-id"
chroot "$live" usermod -p '!' root
systemctl --root="$live" set-default multi-user.target
systemctl --root="$live" disable sshd.service systemd-networkd.service
for unit in getty@tty1 serial-getty@ttyS0; do
    install -d "$live/etc/systemd/system/$unit.service.d"
    cat > "$live/etc/systemd/system/$unit.service.d/prata-live.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
EOF
done
systemctl --root="$live" enable getty@tty1.service serial-getty@ttyS0.service
printf '%s\n' 'Gentoo Prata K0 Live' 'prata-install: deploy offline da Midia Core' \
    'prata-recovery: checkpoint e recuperacao Btrfs/ESP' > "$live/etc/issue"

mksquashfs "$live" "$stage/squashfs.img" -noappend -comp zstd -processors 4 -quiet
dracut --conf /dev/null --confdir "$stage/dracut.conf.d" --no-hostonly --no-hostonly-cmdline \
    --reproducible --kmoddir "$stage/k0/usr/lib/modules/$k0_release" --no-early-microcode \
    --add 'dmsquash-live bash btrfs plymouth' \
    --add-drivers 'isofs squashfs loop overlay sr_mod ahci mptspi vmw_pvscsi usb-storage uas xhci_pci' \
    "$stage/live-initramfs.img" "$k0_release"
lsinitrd -m "$stage/live-initramfs.img" | grep -Fx dmsquash-live
prata_splash_check_initramfs "$project" "$stage/live-initramfs.img"

for edition in $profile recovery; do
    tree=$stage/$edition
    if [[ $edition == $profile ]]; then
        label=PRATA_${profile^^}
        title="Gentoo Prata ${profile^} - Instalador offline"
        output=gentoo-performance-${profile}-amd64.iso
    else
        label=PRATA_RECOVERY
        title='Gentoo Prata Recovery - Ambiente K0'
        output=gentoo-performance-recovery-amd64.iso
    fi
    install -d "$tree/boot/grub" "$tree/LiveOS"
    cp -a "$stage/k0/boot/vmlinuz" "$tree/boot/vmlinuz-k0"
    cp -a "$stage/live-initramfs.img" "$tree/boot/initramfs-k0-live.img"
    cp -a --reflink=auto "$stage/squashfs.img" "$tree/LiveOS/"
    if [[ $edition == recovery ]]; then
        normal_args=$PRATA_DIAGNOSTIC_ARGS
        menu_style=menu
    else
        normal_args="$PRATA_SPLASH_ARGS console=tty0"
        menu_style=hidden
    fi
    cat > "$tree/boot/grub/grub.cfg" <<EOF
set default=0
set timeout=3
set timeout_style=$menu_style
serial --unit=0 --speed=115200
terminal_input console serial
terminal_output console serial
menuentry '$title' {
    linux /boot/vmlinuz-k0 root=live:LABEL=$label rd.live.image rd.live.overlay.overlayfs=1 $normal_args
    initrd /boot/initramfs-k0-live.img
}
menuentry 'PrataOS - Diagnostico (texto)' {
    linux /boot/vmlinuz-k0 root=live:LABEL=$label rd.live.image rd.live.overlay.overlayfs=1 $PRATA_DIAGNOSTIC_ARGS
    initrd /boot/initramfs-k0-live.img
}
EOF
    if [[ $edition == $profile ]]; then
        install -d "$tree/prata"
        cp -a --reflink=auto "$release/gentoo-prata-${profile}-stage4.tar.zst" "$kernels/"{k0,k1}.tar.zst "$nvidia" "$tree/prata/"
        (cd "$tree/prata"; sha256sum gentoo-prata-${profile}-stage4.tar.zst k0.tar.zst k1.tar.zst "$(basename "$nvidia")" > SHA256SUMS)
    fi
    # Catalyst generates the final ISO and EFI El Torito entry.
    env clst_shdir="$(dirname "$(dirname "$catalyst_create")")" clst_hostarch=amd64 \
        clst_target_path="$tree" clst_iso_volume_id="$label" \
        bash "$catalyst_create" "$stage/output/$output"
    xorriso -indev "$stage/output/$output" -report_el_torito plain > "$stage/output/$edition.eltorito" 2>&1
    grep -E 'El Torito boot img.*UEFI' "$stage/output/$edition.eltorito"
done
mv -f "$stage/output/"* "$release/"
(cd "$release"; sha256sum gentoo-prata-${profile}-stage4.tar.zst gentoo-performance-{${profile},recovery}-amd64.iso > SHA256SUMS)
