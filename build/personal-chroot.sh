#!/usr/bin/env bash
set -euo pipefail
network=${1:?}; root=${2:?}; shift 2
[[ $root == "${run:?}"/roots/* && -d $root ]]
ns=(--mount --pid --fork --kill-child --propagation private)
case "$network" in online) ;; offline) ns+=(--net) ;; *) exit 2 ;; esac
exec unshare "${ns[@]}" bash -c '
    set -euo pipefail
    root=$1; shift
    mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"
    mount -t sysfs -o ro,nosuid,nodev,noexec sysfs "$root/sys"
    mount -t tmpfs -o mode=755,nosuid,noexec tmpfs "$root/dev"
    for dev in null zero random urandom tty; do
        touch "$root/dev/$dev"
        mount --bind "/dev/$dev" "$root/dev/$dev"
    done
    mkdir "$root/dev/shm" "$root/dev/pts"
    mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs "$root/dev/shm"
    mount -t devpts -o newinstance,ptmxmode=0666,mode=0620,gid=5,nosuid,noexec devpts "$root/dev/pts"
    ln -s pts/ptmx "$root/dev/ptmx"
    ln -s /proc/self/fd "$root/dev/fd"
    ln -s fd/0 "$root/dev/stdin"
    ln -s fd/1 "$root/dev/stdout"
    ln -s fd/2 "$root/dev/stderr"
    mount -t tmpfs -o mode=755,nosuid,nodev tmpfs "$root/run"
    exec chroot "$root" /usr/bin/setpriv --no-new-privs \
        --bounding-set=-sys_admin,-mknod,-sys_rawio,-sys_module,-sys_boot,-sys_ptrace,-net_admin,-net_raw,-sys_chroot \
        /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin TERM=dumb HOME=/root LC_ALL=C "$@"
' bash "$root" "$@"
