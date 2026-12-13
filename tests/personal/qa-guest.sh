#!/usr/bin/env bash
# The read-only QA CD carries the expected releases.
set -euo pipefail
export LC_ALL=C
mode=${1:?Use live, recovery, install, keyboard, ventoy, k3 ou k0}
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
grep -Fqw 'module.sig_enforce=1' /proc/cmdline
grep -Fq '[integrity]' /sys/kernel/security/lockdown
[[ -d /sys/class/tpm/tpm0 && $(cat /sys/class/tpm/tpm0/tpm_version_major) == 2 ]]
if [[ $EUID == 0 ]]; then
    event_log=/sys/kernel/security/tpm0/binary_bios_measurements
    [[ -n $(head -c 1 "$event_log" | od -An -tx1) ]]
    printf 'TPM 2.0 e log de medições UEFI presentes.\n'
    sha256sum "$event_log"
fi
for pcr in 0 4 7 11; do
    read -r value < "/sys/class/tpm/tpm0/pcr-sha256/$pcr"
    [[ $value =~ ^[[:xdigit:]]{64}$ ]]
    printf 'PCR-SHA256-%s=%s\n' "$pcr" "$value"
done
verify_keyboard() {
    local layout=$1 actual
    [[ $EUID != 0 && ${XDG_SESSION_TYPE:-} == wayland && $layout =~ ^[A-Za-z0-9_-]+(\+[A-Za-z0-9_-]+)?$ ]]
    actual=$(gsettings get org.gnome.desktop.input-sources sources)
    [[ $actual == "[('xkb', '$layout')]" ]]
    printf 'Teclado da sessão Wayland: %s\n' "$actual"
}

verify_live_policy() {
    [[ $(id -un) == live && $(hostnamectl --static) == prataos-live ]]
    case " $(id -Gn) " in
        *" wheel "*|*" sudo "*|*" disk "*|*" root "*) return 1 ;;
    esac
    local result=0
    pkexec --disable-internal-agent /usr/bin/id -u || result=$?
    [[ $result == 126 || $result == 127 ]]
    [[ -f /usr/share/applications/calamares.desktop &&
        ! -e /usr/share/applications/gentoo-installer.desktop ]]
    printf 'Conta Live sem grupos administrativos; pkexec genérico negado.\n'
}

case "$mode" in
    live|recovery|install|ventoy)
        edition=$mode
        case "$mode" in install|ventoy) edition=live ;; esac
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
        if [[ -f $data/installer-revision && $mode == live ]]; then
            verify_live_policy
        fi
        if [[ $mode == ventoy ]]; then
            [[ -e /sys/firmware/efi/efivars/VentoyOsParam-77772020-2e77-6576-6e74-6f792e6e6574 ]]
            grep -FH '/run/initramfs/prata-ventoy/usb/' /sys/class/block/loop*/loop/backing_file
        fi
        if [[ $mode == install ]]; then
            if [[ -f $data/installer-revision ]]; then verify_keyboard "${2:?Informe o XKB selecionado}"; fi
            [[ -b /dev/disk/by-id/virtio-PRATA_QA ]]
            lsblk -o NAME,SERIAL,FSTYPE,PARTTYPE /dev/disk/by-id/virtio-PRATA_QA
            lsblk -nr -o FSTYPE /dev/disk/by-id/virtio-PRATA_QA | grep -Fx btrfs
            lsblk -nr -o FSTYPE /dev/disk/by-id/virtio-PRATA_QA | grep -Fx vfat
        fi
        ;;
    keyboard)
        read -r release < "$data/k3.release"
        [[ $(uname -r) == "$release" && $(findmnt -no FSTYPE /) == btrfs ]]
        verify_keyboard "${2:?Informe o XKB selecionado}"
        ;;
    k0|k3)
        read -r release < "$data/$mode.release"
        [[ $(uname -r) == "$release" && $(findmnt -no FSTYPE /) == btrfs ]]
        [[ $(findmnt -nro FSTYPE --mountpoint /boot/efi) == vfat ]]
        for image in EFI/BOOT/BOOTX64.EFI EFI/PrataOS/k0.efi EFI/PrataOS/k3.efi; do
            sbverify --cert "$data/secure-boot-db.pem" "/boot/efi/$image"
        done
        (cd /boot/efi; sha256sum --strict -c "$data/installed.sha256")
        order=$(efibootmgr -v)
        current=$(awk '$1 == "BootCurrent:" {print $2}' <<< "$order")
        first=$(awk '$1 == "BootOrder:" {split($2, entries, ","); print entries[1]}' <<< "$order")
        [[ $current =~ ^[[:xdigit:]]{4}$ && $current == "$first" ]]
        grep -Fi "Boot$current* PrataOS (rEFInd)" <<< "$order" | grep -Fi 'File(\EFI\BOOT\BOOTX64.EFI)'
        grep -Fx 'default_selection "PrataOS K3"' /boot/efi/EFI/BOOT/refind.conf
        grep -Fx 'menuentry "PrataOS K3" {' /boot/efi/EFI/BOOT/refind.conf
        grep -Fx 'menuentry "PrataOS K0 (Recovery)" {' /boot/efi/EFI/BOOT/refind.conf
        ;;
    *) exit 2 ;;
esac
printf 'PRATA QA OK %s\n' "${mode^^}"
printf 'PRATA_QA_OK %s %s\n' "$run" "$mode"
