#!/bin/bash
# Discover the ISO selected by Ventoy without using its injected initramfs.
set -euo pipefail
export LC_ALL=C

# Ventoy publishes a packed 512-byte ventoy_os_param after the four efivarfs
# attribute bytes. Offset references below are within ventoy_os_param.
ventoy_parameters() {
    local -a bytes
    local raw i value sum=0 partition fs size=0 path='' char guid='' magic=''
    raw=$(od -An -v -tu1 -w517 -N517 -- "$1") || return 1
    read -r -a bytes <<< "$raw"
    [[ ${#bytes[@]} == 516 ]] || return 1
    for ((i=4; i<516; ++i)); do
        sum=$((sum + bytes[i]))
    done
    ((sum % 256 == 0)) || return 1
    for ((i=4; i<20; ++i)); do
        printf -v char '%02x' "${bytes[i]}"
        magic+=$char
    done
    [[ $magic == 20207777772e76656e746f792e6e6574 ]] || return 1
    for ((i=21; i<37; ++i)); do
        printf -v char '%02x' "${bytes[i]}"
        guid+=$char
    done
    [[ $guid != 00000000000000000000000000000000 ]] || return 1
    partition=$((bytes[45] + (bytes[46] << 8)))
    fs=$((bytes[47] + (bytes[48] << 8)))
    ((partition > 0)) || return 1
    for ((i=440; i>=433; --i)); do
        size=$(((size << 8) | bytes[i]))
    done
    ((size > 0)) || return 1
    for ((i=49; i<433; ++i)); do
        value=${bytes[i]}
        ((value != 0)) || break
        ((value >= 32 && value != 127)) || return 1
        printf -v char '%02x' "$value"
        printf -v char '%b' "\\x$char"
        path+=$char
    done
    ((i < 433)) || return 1
    [[ $path == /* && $path != */ && $path != *//* ]] || return 1
    case "$path/" in
        */../*|*/./*|*\\*) return 1 ;;
    esac
    printf '%s\n' "$guid" "$partition" "$fs" "$size" "$path"
}

ventoy_partition() {
    local guid=$1 number=$2 sys base part actual match=''
    for sys in /sys/class/block/*; do
        [[ ! -e $sys/partition && -b /dev/${sys##*/} ]] || continue
        base=$(readlink -f -- "$sys") || continue
        [[ $base =~ /usb[0-9]+/ ]] || continue
        # Disk GUID lives in the boot sector of the physical USB device.
        actual=$(od -An -v -tx1 -j384 -N16 -- "/dev/${sys##*/}" 2>/dev/null) || continue
        [[ ${actual//[[:space:]]/} == "$guid" ]] || continue
        for part in "$base"/*; do
            [[ -r $part/partition && $(<"$part/partition") == "$number" &&
                -b /dev/${part##*/} ]] || continue
            [[ -z $match ]] || return 1
            match="/dev/${part##*/}"
        done
    done
    [[ -n $match ]] && printf '%s\n' "$match"
}

ventoy_mount() {
    local fs=$1 part=$2 dir=$3 type options=ro,nodev,nosuid,noexec,nosymfollow
    type=$(blkid -p -s TYPE -o value -- "$part") || return 1
    case "$fs:$type" in
        0:exfat|5:vfat) ;;
        1:ntfs) type=ntfs3 ;;
        2:ext2) ;;
        2:ext3|2:ext4) options+=,noload ;;
        3:xfs) options+=,norecovery ;;
        4:udf) ;;
        *) return 1 ;;
    esac
    mount -t "$type" -o "$options" -- "$part" "$dir"
}

ventoy_main() {
    local var=/sys/firmware/efi/efivars/VentoyOsParam-77772020-2e77-6576-6e74-6f792e6e6574
    local state=/run/initramfs/prata-ventoy media params part dir iso loopdev label hash
    local -a image
    [[ -r $var && ! -e $state/mapped ]] || return 0
    # Share the same signed command-line parser used by the verity wrapper.
    source /sbin/dmsquash-live-root
    params=$(prata_read_live_parameters < /proc/cmdline) || return 1
    read -r label hash <<< "$params"
    [[ ! -b /dev/disk/by-label/$label ]] || return 0
    if ! media=$(ventoy_parameters "$var"); then
        echo 'PrataOS Ventoy: parâmetro EFI inválido.' >&2
        return 1
    fi
    mapfile -t image <<< "$media"
    part=$(ventoy_partition "${image[0]}" "${image[1]}") || return 1
    dir=$state/usb
    mkdir -p -m 700 -- "$dir"
    mountpoint -q -- "$dir" && return 1
    ventoy_mount "${image[2]}" "$part" "$dir" || return 1
    iso="$dir${image[4]}"
    # nosymfollow protects opens on this mount. Also reject symlinked paths
    # before looking at the size or creating the read-only loop device.
    if [[ $(readlink -f -- "$iso") != "$iso" || ! -f $iso || -L $iso ||
          $(stat -c %s -- "$iso") != "${image[3]}" ]] ||
        ! loopdev=$(losetup --find --show --read-only -- "$iso"); then
        umount -- "$dir"
        return 1
    fi
    if ! (prata_check_media "$loopdev" "$label"); then
        losetup -d -- "$loopdev"
        umount -- "$dir"
        return 1
    fi
    # udev handles the ISO9660 label with the usual dmsquash rule. The
    # verity wrapper still authenticates every block using the UKI hash.
    printf '%s\n' "$loopdev" > "$state/mapped"
    echo "PrataOS Ventoy: $label em $loopdev (origem $part, somente leitura)." >&2
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    ventoy_main
fi
