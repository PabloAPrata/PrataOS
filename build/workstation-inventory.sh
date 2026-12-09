#!/usr/bin/env bash
# Read-only on the workstation. Output can contain serials and UUIDs.
set -euo pipefail
umask 077
export LC_ALL=C
out=$(realpath -m -- "${1:?Informe um novo diretório Linux para o inventário}")
mkdir -- "$out"
run() {
    local name=$1 status=0
    shift
    "$@" >"$out/$name.txt" 2>&1 || status=$?
    printf '%s\t%s\n' "$name" "$status" >> "$out/status.tsv"
}
date -u +%FT%TZ > "$out/collected-at"
run kernel uname -srvmo
run cpu lscpu
run topology lscpu -e
run cpuflags cpuid2cpuflags
run dmi dmidecode -t bios -t memory
run pci lspci -nnvvk
run usb lsusb -t
run storage lsblk -o NAME,MODEL,SERIAL,TRAN,SIZE,FSTYPE,UUID,PARTUUID,MOUNTPOINTS
run btrfs btrfs filesystem usage /
run subvolumes btrfs subvolume list /
run boot efibootmgr -v
run boot-time systemd-analyze
run boot-files find /boot -maxdepth 2 -type f -printf '%P\n'
run config zcat /proc/config.gz
run interrupts cat /proc/interrupts
run modules lsmod
run bluetooth journalctl -b -u bluetooth --no-pager
run pipewire journalctl --user -b -u pipewire -u wireplumber --no-pager
run tpm journalctl -b -g 'tpm2-id' --no-pager
run firmware bash -c 'journalctl -b -k --no-pager | grep -Ei "firmware|microcode|iwlwifi|Bluetooth|nvme|IOMMU"'
run edid bash -c 'for file in /sys/class/drm/*/edid; do [[ -s $file ]] && { printf "%s\n" "$file"; od -An -tx1 -v "$file"; }; done'
run aliases bash -c 'find /sys/devices -name modalias -print0 | xargs -0 -r grep -H .'
run affinity bash -c 'grep -H . /proc/irq/*/effective_affinity_list'
run pstate bash -c 'grep -H . /sys/devices/system/cpu/amd_pstate/status /sys/devices/system/cpu/cpufreq/policy*/{scaling_driver,scaling_governor,energy_performance_preference}'
run builtin bash -c 'cat /lib/modules/"$(uname -r)"/modules.builtin* | tr "\000" "\n"'
run modinfo bash -c 'for m in nvme ahci btrfs r8169 iwlwifi btintel btusb snd_hda_intel xpad nouveau nvidia; do modinfo "$m"; done'
for dev in /dev/nvme[0-9]*; do
    [[ ${dev##*/} =~ ^nvme[0-9]+$ ]] && run "${dev##*/}-smart" nvme smart-log "$dev"
done
for image in /boot/initramfs*; do
    [[ -f $image ]] && run "${image##*/}" lsinitrd "$image"
done
(cd "$out"; find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
printf '%s\n' "$out"
