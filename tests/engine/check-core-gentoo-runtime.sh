#!/usr/bin/env bash
set -euo pipefail
umask 077

# Run as root in the disposable Gentoo Testing VM. The ISO is mounted read-only.
[[ $# == 4 && $EUID == 0 && -d /sys/firmware/efi ]]
[[ $(</sys/class/dmi/id/sys_vendor) == 'VMware, Inc.' ]]
exec unshare --mount --propagation private bash -s -- "$@" <<'QA'
set -euo pipefail
umask 077
iso=$(realpath -e -- "$1")
trust=$(realpath -e -- "$2")
installer=$(realpath -e -- "$3")
suite=$(realpath -e -- "$4")
[[ ! -e /sys/module/scsi_debug && -d /run/initramfs && ! -e /run/initramfs/live ]]

work=$(mktemp -d /run/prata-core-qa.XXXXXXXX)
loaded=0
usr_overlay=0
initramfs_bind=0
media_mounted=0
cleanup() {
    local status=$?
    if (( media_mounted )); then umount /run/initramfs/live || status=1; fi
    if (( initramfs_bind )); then umount /run/initramfs || status=1; fi
    if (( usr_overlay )); then umount --lazy /usr || status=1; fi
    if (( loaded )); then modprobe -r scsi_debug || status=1; fi
    rm -rf -- "$work"
    exit "$status"
}
trap cleanup EXIT

mkdir -p "$work"/{upper,overlay,initramfs/live}
mount -t overlay overlay -o "lowerdir=/usr,upperdir=$work/upper,workdir=$work/overlay" /usr
usr_overlay=1
mount --bind "$work/initramfs" /run/initramfs
initramfs_bind=1
mount -o loop,ro,nosuid,nodev,noexec "$iso" /run/initramfs/live
media_mounted=1
install -d -m755 /usr/lib/prata-installer /usr/share/prata-installer/trust
install -m644 -- "$installer/"{install-core,storage-layout,core-payload}.sh /usr/lib/prata-installer/
install -m644 -- "$trust/"{core-manifest.ref,core-manifest.ref.sig,releases.gpg} /usr/share/prata-installer/trust/

modprobe scsi_debug dev_size_mb=8 virtual_gb=9 num_parts=0
loaded=1
udevadm settle
mapfile -t candidates < <(lsblk -dnro KNAME,MODEL | awk '$2 == "scsi_debug" { print $1 }')
[[ ${#candidates[@]} == 1 && ${candidates[0]} =~ ^sd[a-z]+$ ]]
disk=${candidates[0]}
device_id=
for link in /dev/disk/by-id/*; do
    [[ -L $link && $(readlink -e -- "$link") == /dev/"$disk" ]] || continue
    device_id=${link##*/}
    break
done
[[ -n $device_id && $(blockdev --getsize64 "/dev/$disk") == 9663676416 ]]

printf 'Gentoo %s, UEFI, ferramenta %s\n' "$(uname -r)" "$(gpgv --version | sed -n '1p')"
printf 'ISO %s, destino de QA %s\n' "$(findmnt -n -o FSTYPE /run/initramfs/live)" "$device_id"
writes_before=$(awk '{ print $5, $7 }' "/sys/class/block/$disk/stat")
PRATA_QA_CORE_DEVICE=$device_id "$suite" --exact preflight::tests::signed_core_runtime_on_gentoo --ignored
[[ $(awk '{ print $5, $7 }' "/sys/class/block/$disk/stat") == "$writes_before" ]]
printf '%s\n' 'Pré-voo assinado, recusa de sequência divergente e contadores de gravação verificados.'
QA
