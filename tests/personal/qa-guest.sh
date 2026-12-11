#!/usr/bin/env bash
# The read-only QA CD carries the expected releases.
set -euo pipefail
export LC_ALL=C
mode=${1:?Use live, recovery, install, k3 ou k0}
data=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
read -r run < "$data/run"
[[ -d /sys/firmware/efi/efivars ]]
case "$mode" in
    recovery|k0|k3)
        [[ $EUID == 0 && -c /dev/ttyS0 ]]
        exec > >(tee /dev/ttyS0) 2>&1
        ;;
esac
guid=8be4df61-93ca-11d2-aa0d-00e098032b8c
for spec in SecureBoot:1 SetupMode:0; do
    var=${spec%:*}
    value=$(od -An -tu1 -j4 -N1 "/sys/firmware/efi/efivars/$var-$guid" | tr -d '[:space:]')
    [[ $value == "${spec#*:}" ]]
    printf '%s=%s\n' "$var" "$value"
done
cat /proc/cmdline
grep -Fq '[integrity]' /sys/kernel/security/lockdown
case "$mode" in
    live|recovery|install)
        edition=$mode
        [[ $mode != install ]] || edition=live
        read -r release < "$data/k0.release"
        [[ $(uname -r) == "$release" ]]
        expected=$(cat "$data/$edition.root-hash")
        read -ra args < /proc/cmdline
        printf '%s\n' "${args[@]}" | grep -Fx "root=live:CDLABEL=PRATA_${edition^^}"
        printf '%s\n' "${args[@]}" | grep -Fx "prata.verity=$expected"
        if [[ $EUID == 0 ]]; then
            veritysetup status prata-verified
            dmsetup table prata-verified | awk -v h="$expected" 'NR==1 && $3=="verity" && $12==h {ok=1} END {exit !(NR==1 && ok)}'
            dmsetup status prata-verified | awk 'NR==1 && $3=="verity" && $4=="V" {ok=1} END {exit !(NR==1 && ok)}'
        else
            # The signed Live account is locked and the installer alone has a Polkit rule.
            mapper=''
            for name in /sys/block/dm-*/dm/name; do
                [[ -r $name ]] || continue
                if [[ $(cat "$name") == prata-verified ]]; then
                    mapper=${name%/dm/name}
                    break
                fi
            done
            [[ -n $mapper && $(cat "$mapper/ro") == 1 ]]
            printf 'prata-verified somente leitura: %s\n' "${mapper##*/}"
        fi
        if [[ $mode == install ]]; then
            [[ -b /dev/disk/by-id/virtio-PRATA_QA ]]
            lsblk -o NAME,SERIAL,FSTYPE,PARTTYPE /dev/disk/by-id/virtio-PRATA_QA
            lsblk -nr -o FSTYPE /dev/disk/by-id/virtio-PRATA_QA | grep -Fx btrfs
            lsblk -nr -o FSTYPE /dev/disk/by-id/virtio-PRATA_QA | grep -Fx vfat
        fi
        ;;
    k0|k3)
        read -r release < "$data/$mode.release"
        [[ $(uname -r) == "$release" && $(findmnt -no FSTYPE /) == btrfs ]]
        [[ $(findmnt -nro FSTYPE --mountpoint /boot/efi) == vfat ]]
        for image in EFI/BOOT/BOOTX64.EFI EFI/PrataOS/k0.efi EFI/PrataOS/k3.efi; do
            sbverify --cert "$data/secure-boot-db.pem" "/boot/efi/$image"
        done
        (cd /boot/efi; sha256sum --strict -c "$data/installed.sha256")
        grep -Fx 'default_selection "Windows Boot Manager"' /boot/efi/EFI/BOOT/refind.conf
        grep -Fx 'menuentry "PrataOS K3" {' /boot/efi/EFI/BOOT/refind.conf
        grep -Fx 'menuentry "PrataOS K0 (Recovery)" {' /boot/efi/EFI/BOOT/refind.conf
        ;;
    *) exit 2 ;;
esac
printf 'PRATA QA OK %s\n' "${mode^^}"
printf 'PRATA_QA_OK %s %s\n' "$run" "$mode"
