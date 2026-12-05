#!/usr/bin/env bash
set -euo pipefail
umask 077

tools=$(dirname -- "$(readlink -e -- "${BASH_SOURCE[0]}")")
source "$tools/core-payload.sh"
media=${PRATA_MEDIA:-/run/initramfs/live}
payload=$media/prata
preflight_only=false
if [[ ${1:-} == --preflight ]]; then
    preflight_only=true
    shift
fi
disk=${1:?Informe /dev/disk/by-id/IDENTIFICADOR}
profile=${2:?Informe virtual ou physical}
[[ $EUID == 0 && -d /sys/firmware/efi ]]
[[ $profile == virtual || $profile == physical ]]
if $preflight_only; then
    [[ $# == 2 || $# == 3 ]]
    expected_manifest=${3-}
    if [[ $# == 3 && ! $expected_manifest =~ ^[a-f0-9]{64}$ ]]; then
        printf 'Informe um SHA-256 de manifesto válido.\n' >&2
        exit 1
    fi
else
    [[ $# == 4 ]]
    hostname=$3
    user=$4
    expected_manifest=
    [[ $hostname =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]]
    [[ $user =~ ^[a-z_][a-z0-9_-]{0,30}$ && $user != root ]]
fi

stage4=$PRATA_CORE_STAGE4
nvidia=$PRATA_CORE_NVIDIA
verify_payload() {
    local manifest
    manifest=$(prata_core_manifest "$payload" "$profile") || return 1
    manifest_digest=$(prata_core_manifest_digest "$manifest") || return 1
    if [[ -n $expected_manifest && $manifest_digest != "$expected_manifest" ]]; then
        printf 'O manifesto não corresponde ao SHA-256 esperado.\n' >&2
        return 1
    fi
    prata_core_verify_files "$payload" "$manifest"
}

if $preflight_only; then
    verify_payload >&2 || { printf 'Payload Core inválido.\n' >&2; exit 1; }
    disk_info=$(bash "$tools/storage-layout.sh" inspect "$disk")
    printf 'PRATA_PREFLIGHT_V1\t%s\t%s\n%s\n' "$profile" "$manifest_digest" "$disk_info"
    exit 0
fi

verify_payload || { printf 'Payload Core inválido.\n' >&2; exit 1; }
disk_info=$(bash "$tools/storage-layout.sh" inspect "$disk")
IFS=$'\t' read -r version expected_size expected_sequence <<< "$disk_info"
[[ $version == PRATA_DISK_V1 && $expected_size =~ ^[0-9]+$ && $expected_sequence =~ ^[1-9][0-9]*$ ]]
bash "$tools/storage-layout.sh" plan "$disk"
printf 'Instalação Core offline, perfil %s, hostname %s, usuário %s.\n' "$profile" "$hostname" "$user"
read_password() {
    local first second
    printf 'Senha de %s: ' "$1" >&2
    IFS= read -rs first
    printf '\nRepita a senha de %s: ' "$1" >&2
    IFS= read -rs second
    printf '\n' >&2
    [[ -n $first && $first == "$second" ]] || { echo 'As senhas devem coincidir e conter caracteres.' >&2; return 1; }
    printf '%s' "$first"
}
user_password=$(read_password "$user")
root_password=$(read_password root)
[[ $user_password != "$root_password" ]] || { echo 'Use senhas distintas para a conta local e root.' >&2; exit 2; }
exec 9>>/run/prata-storage-layout.lock
flock -n 9 || { printf 'Outra operação de instalação está em execução.\n' >&2; exit 1; }
bash "$tools/storage-layout.sh" apply "$disk" "$expected_size" "$expected_sequence"

esp=$disk-part1
root_part=$disk-part2
root_uuid=$(blkid -s UUID -o value "$root_part")
esp_uuid=$(blkid -s UUID -o value "$esp")
temp=$(mktemp -d /run/prata-install.XXXXXX)
root=$temp/root
mkdir "$root"
cleanup() {
    if mountpoint -q "$root"; then umount -R "$root" || return; fi
    rm -rf -- "$temp"
}
trap cleanup EXIT
mount -o subvol=@root "$root_part" "$root"
zstd -qdc -- "$payload/$stage4" |
    tar --extract --numeric-owner --acls --xattrs --xattrs-include='*' -f - -C "$root"
[[ -x $root/usr/lib/systemd/systemd && -x $root/usr/bin/startplasma-wayland ]]
install -d "$root"/{boot,home,srv/{games,ai,render},var/cache,.snapshots,swap}
mount -o umask=0077 "$esp" "$root/boot"
mount -o subvol=@home "$root_part" "$root/home"
cat > "$root/etc/fstab" <<EOF
UUID=$root_uuid / btrfs defaults,subvol=@root 0 0
UUID=$esp_uuid /boot vfat umask=0077 0 2
UUID=$root_uuid /home btrfs defaults,subvol=@home 0 0
UUID=$root_uuid /srv/games btrfs defaults,subvol=@games 0 0
UUID=$root_uuid /srv/ai btrfs defaults,subvol=@ai 0 0
UUID=$root_uuid /srv/render btrfs defaults,subvol=@render 0 0
UUID=$root_uuid /var/cache btrfs defaults,subvol=@cache 0 0
UUID=$root_uuid /.snapshots btrfs defaults,subvol=@snapshots 0 0
UUID=$root_uuid /swap btrfs defaults,subvol=@swap 0 0
EOF
printf '%s\n' "$hostname" > "$root/etc/hostname"
chroot "$root" useradd --create-home --groups wheel --shell /bin/bash "$user"
printf '%s:%s\n' "$user" "$user_password" root "$root_password" | chroot "$root" chpasswd
unset user_password root_password

bootctl --esp-path="$root/boot" --no-variables install
bash "$tools/install-kernel.sh" "$payload/k0.tar.zst" --offline-root "$root"
if [[ $profile == virtual ]]; then
    bash "$tools/install-kernel.sh" "$payload/k1.tar.zst" --offline-root "$root"
    entry=prata-k1.conf
    # Keep a normal password-authenticated serial console on the virtual profile.
    systemctl --root="$root" enable serial-getty@ttyS0.service
else
    tar -xf "$payload/$nvidia" -C "$temp"
    bundle=$temp/nvidia-k2
    (cd "$bundle"; sha256sum --strict -c SHA256SUMS)
    bash "$bundle/profile/install-profile.sh" "$root"
    install -d "$root/run/prata-binpkgs"
    mount -t proc proc "$root/proc"
    mount -t sysfs -o ro sysfs "$root/sys"
    mount --rbind /dev "$root/dev"
    mount --make-rslave "$root/dev"
    mount --bind "$bundle/binpkgs" "$root/run/prata-binpkgs"
    unshare --net -- chroot "$root" env PKGDIR=/run/prata-binpkgs \
        emerge --usepkgonly --getbinpkg=n --binpkg-respect-use=y =x11-drivers/nvidia-drivers-595.112.07-r2
    bash "$tools/install-kernel.sh" "$bundle/k2-nvidia.tar.zst" --offline-root "$root"
    entry=prata-k2.conf
fi
printf 'default %s\ntimeout 3\n' "$entry" > "$root/boot/loader/loader.conf"
[[ -s $root/boot/EFI/BOOT/BOOTX64.EFI && -s $root/boot/loader/entries/$entry ]]
[[ -s $root/boot/loader/entries/prata-k0.conf && -d $root/home/$user ]]
[[ -f $root/etc/machine-id && ! -s $root/etc/machine-id ]]
sync
printf 'Instalação offline concluída. Disco %s, sistema %s, entrada %s.\n' "$disk" "$root_uuid" "$entry"
