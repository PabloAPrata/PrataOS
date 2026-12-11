#!/bin/bash
check() { return 255; }
depends() { echo dmsquash-live; }
installkernel() {
    hostonly='' instmods dm_verity loop iso9660 sha256 exfat vfat nls_cp437 nls_iso8859-1
    hostonly='' instmods -o ntfs3 ext4 xfs udf
}
install() {
    inst_multiple veritysetup losetup mount umount mountpoint blkid readlink od mkdir stat
    local original
    original=$(find "$dracutbasedir/modules.d" -type f -path '*/[0-9][0-9]dmsquash-live/dmsquash-live-root.sh')
    [[ -f $original ]] || return 1
    inst_script "$original" /sbin/prata-dmsquash-original
    # Replace the entry point after dmsquash-live has installed its udev rules.
    rm -f -- "$initdir/sbin/dmsquash-live-root"
    inst_script "$moddir/prata-live-root.sh" /sbin/dmsquash-live-root
    inst_script "$moddir/prata-ventoy.sh" /sbin/prata-ventoy
    inst_hook initqueue/settled 90 "$moddir/prata-ventoy-settled.sh"
}
