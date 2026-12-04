#!/usr/bin/env bash
set -euo pipefail

# Install a storage QA fixture on a freshly provisioned virtual disk.
[[ $# == 4 && $EUID == 0 && $(hostname) == gentoo-performance ]]
disk=${1:?Informe o disco vazio já particionado}
kernel=${2:?Informe o pacote K0}
install_kernel=${3:?Informe o script install-kernel.sh}
address=${4:?Informe o endereço atual da Testing em CIDR}
[[ $disk =~ ^/dev/disk/by-id/[^/]+$ && -b $disk ]]
[[ $(lsblk -b -dnro SIZE "$disk") == 34359738368 ]]
[[ $(lsblk -dno VENDOR "$disk" | xargs) == VMware, ]]
esp=$disk-part1
root=$disk-part2
[[ $(blkid -s LABEL -o value "$esp") == PRATA_ESP && $(blkid -s LABEL -o value "$root") == prata-root ]]
[[ -z $(lsblk -dnro MOUNTPOINTS "$root") && -z $(lsblk -dnro MOUNTPOINTS "$esp") ]]
read -r gateway dev < <(ip -4 route show default | awk 'NR==1 {print $3, $5}')
[[ $address =~ ^[0-9.]+/[0-9]+$ && $gateway =~ ^[0-9.]+$ && $dev =~ ^[[:alnum:]_.-]+$ ]]
ip -o -4 addr show dev "$dev" | awk '{print $4}' | grep -Fxq "$address"
uuid=$(blkid -s UUID -o value "$root")
esp_uuid=$(blkid -s UUID -o value "$esp")
printf 'Implantar a fixture em %s e %s a partir do sistema Testing.\n' "$root" "$esp"
printf 'Digite exatamente: IMPLANTAR %s\n' "$uuid"
IFS= read -r confirm
[[ $confirm == "IMPLANTAR $uuid" ]]
[[ $(blkid -s UUID -o value "$root") == "$uuid" && $(blkid -s UUID -o value "$esp") == "$esp_uuid" ]]

target=$(mktemp -d /run/prata-deploy.XXXXXX)
trap 'if mountpoint -q "$target"; then umount -R "$target"; fi; rmdir "$target"' EXIT
mount -o subvol=@root "$root" "$target"
[[ -z $(ls -A "$target") ]]
rsync -aHAXx --numeric-ids \
    --exclude='/boot/*' --exclude='/home/*' --exclude='/root/*' --exclude='/mnt/*' \
    --exclude='/tmp/*' --exclude='/var/tmp/*' --exclude='/var/log/*' --exclude='/var/cache/*' \
    --exclude='/var/db/repos/*' --exclude='/usr/lib/modules/*' --exclude='/etc/machine-id' \
    --exclude='/etc/ssh/ssh_host_*' --exclude='/etc/NetworkManager/system-connections/*' \
    --exclude='/var/lib/NetworkManager/*' --exclude='/var/lib/systemd/random-seed' / "$target/"

install -d "$target"/{boot,home,srv/{games,ai,render},var/cache,.snapshots,swap}
mount -o umask=0077 "$esp" "$target/boot"
printf '%s\n' prata-storage-qa > "$target/etc/hostname"
printf '%s\n' base-k0 > "$target/etc/prata-storage-generation"
truncate -s0 "$target/etc/machine-id"
install -d -m700 "$target/root/.ssh"
install -m600 /root/.ssh/authorized_keys "$target/root/.ssh/authorized_keys"
ssh-keygen -A -f "$target"
chroot "$target" bash -c 'usermod -p "$(openssl passwd -6 "$(openssl rand -base64 32)")" root'
install -d "$target/etc/NetworkManager/system-connections"
cat > "$target/etc/NetworkManager/system-connections/prata-storage-qa.nmconnection" <<EOF
[connection]
id=prata-storage-qa
type=ethernet
interface-name=$dev
[ipv4]
method=manual
address1=$address,$gateway
[ipv6]
method=disabled
EOF
chmod 600 "$target/etc/NetworkManager/system-connections/prata-storage-qa.nmconnection"
systemctl --root="$target" set-default multi-user.target
cat > "$target/etc/fstab" <<EOF
UUID=$uuid / btrfs defaults,subvol=@root 0 0
UUID=$esp_uuid /boot vfat umask=0077 0 2
UUID=$uuid /home btrfs defaults,subvol=@home 0 0
UUID=$uuid /srv/games btrfs defaults,subvol=@games 0 0
UUID=$uuid /srv/ai btrfs defaults,subvol=@ai 0 0
UUID=$uuid /srv/render btrfs defaults,subvol=@render 0 0
UUID=$uuid /var/cache btrfs defaults,subvol=@cache 0 0
UUID=$uuid /.snapshots btrfs defaults,subvol=@snapshots 0 0
UUID=$uuid /swap btrfs defaults,subvol=@swap 0 0
EOF
bootctl --esp-path="$target/boot" --no-variables install
bash "$install_kernel" "$kernel" --offline-root "$target"
printf 'default prata-k0.conf\ntimeout 3\n' > "$target/boot/loader/loader.conf"
sync
printf '%s ' "${address%/*}"
cat "$target/etc/ssh/ssh_host_ed25519_key.pub"
