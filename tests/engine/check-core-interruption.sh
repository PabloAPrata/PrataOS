#!/usr/bin/env bash
set -euo pipefail
umask 077

# Destructive QA. Run only in the isolated VMware guest with a new disposable VMDK.
[[ $# == 2 && $EUID == 0 && $(hostname) == prata-live && -d /sys/firmware/efi ]]
[[ $(</sys/class/dmi/id/sys_vendor) == 'VMware, Inc.' ]]
[[ $(findmnt -nro SOURCE,FSTYPE --mountpoint /run/initramfs/live) == '/dev/sr0 iso9660' ]]
[[ $(findmnt -nro OPTIONS --mountpoint /run/initramfs/live) == ro,* ]]
installer=$(realpath -e -- "$1")
device_id=$2
[[ $device_id =~ ^wwn-0x[[:xdigit:]]+$ ]]
disk=/dev/disk/by-id/$device_id
[[ $(readlink -e -- "$disk") == /dev/sda && $(blockdev --getsize64 "$disk") == 34359738368 ]]
[[ $(lsblk -nr -o TYPE "$disk") == disk && -z $(wipefs --no-act --noheadings "$disk") ]]
[[ $(lsblk -dnro KNAME,TYPE | awk '$1 ~ /^sd/ && $2 == "disk" { print $1 }') == sda ]]

work=$(mktemp -d /run/prata-qa-interrupt.XXXXXXXX)
pid=
cleanup() {
    if [[ -n $pid ]]; then
        kill -TERM -- "-$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
mkdir "$work/bin"
cat > "$work/bin/zstd" <<'SH'
#!/usr/bin/env bash
if [[ $1 == -qdc && ${*: -1} == */gentoo-prata-core-stage4.tar.zst ]]; then
    : > "$PRATA_INTERRUPTION_READY"
    exec sleep 120
fi
exec "$PRATA_REAL_ZSTD" "$@"
SH
chmod 700 "$work/bin/zstd"
printf '%s\n' 'temporary-qa-local' 'temporary-qa-local' 'temporary-qa-root' 'temporary-qa-root' \
    "FORMATAR $device_id 34359738368" > "$work/input"
zstd=$(command -v zstd)
PATH="$work/bin:$PATH" PRATA_REAL_ZSTD="$zstd" PRATA_INTERRUPTION_READY="$work/ready" \
    setsid bash "$installer" "$disk" virtual prata-interrupt-qa qauser \
    < "$work/input" > "$work/install.log" 2>&1 &
pid=$!
deadline=$((SECONDS + 150))
until [[ -e $work/ready ]]; do
    if ! kill -0 "$pid" 2>/dev/null || (( SECONDS >= deadline )); then
        cat "$work/install.log"
        exit 1
    fi
    sleep 1
done
[[ $(lsblk -nr -o TYPE "$disk") == $'disk\npart\npart' ]]
printf 'Interrompendo com SIGTERM após a criação das partições, no início do deploy.\n'
kill -TERM -- "-$pid"
status=0
wait "$pid" || status=$?
pid=
cat "$work/install.log"
[[ $status == 143 ]]
[[ -z $(lsblk -nr -o MOUNTPOINTS "$disk") ]]
flock -n /run/prata-storage-layout.lock true
sync
writes_before=$(awk '{print $5,$7}' /sys/class/block/sda/stat)
if bash "$installer" --preflight "$disk" virtual > "$work/retry.log" 2>&1; then
    cat "$work/retry.log"
    exit 1
fi
cat "$work/retry.log"
grep -Fq 'contém partições ou dispositivos associados' "$work/retry.log"
[[ $(awk '{print $5,$7}' /sys/class/block/sda/stat) == "$writes_before" ]]
printf 'SIGTERM desmontou as partições e liberou o lock. Nova tentativa recusada sem novas gravações.\n'
