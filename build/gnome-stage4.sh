#!/usr/bin/env bash
set -euo pipefail
umask 022
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
root=$1 snapshot=$2 work=$3 revision=$4 source_sha=$5
base=/var/lib/gentoo-performance
[[ $root == "$base"/rootfs/gnome-g03.* && $(realpath -e "$root") == "$root" ]]
[[ $work == "$base"/gnome-g04.* && $(realpath -e "$work") == "$work" ]]
[[ $revision =~ ^[a-f0-9]{40}$ && $source_sha =~ ^[a-f0-9]{64}$ ]]
project=$(cd -- "$(dirname -- "$0")/.." && pwd)
exec 9>"$base/packages.lock"
flock -n 9 || { echo 'Outro build em andamento'; exit 1; }
profile=default/linux/amd64/23.0/desktop/gnome/systemd
[[ $(readlink "$root/etc/portage/make.profile") == /var/db/repos/gentoo/profiles/$profile ]]
[[ $(awk 'NR==1{print $1}' "$root/var/db/repos/gentoo/metadata/timestamp.commit") == "$snapshot" ]]
grep -Fxq "snapshot=$snapshot" "$root/var/lib/prata-gnome-preflight.txt"
grep -Fxq "profile=$profile" "$root/var/lib/prata-gnome-preflight.txt"
for d in "$root" "$root/dev" "$root/proc" "$root/sys" "$root/run"; do
    [[ -d $d && ! -L $d ]] || { echo "Diretorio inesperado: $d"; exit 1; }
done
mounts=$(findmnt -rn -o TARGET)
if grep -Fq "$root/" <<< "$mounts"; then echo 'Rootfs possui montagens ativas'; exit 1; fi
avail=$(df -B1 --output=avail "$work" | tail -1 | tr -d ' ')
[[ $avail =~ ^[0-9]+$ && $avail -ge $((35*1024**3)) ]] || { echo 'Menos de 35 GiB livres: ampliar espaco da Builder sem apagar releases anteriores'; exit 1; }
# Verificar que o rootfs mantem exatamente as configuracoes aprovadas em G03.
for pair in 'config/portage/package.use/base etc/portage/package.use/prata-base' 'config/portage/make.conf etc/portage/make.conf'; do
    read -r src dst <<< "$pair"
    cmp -s <(sed 's/\r$//' "$project/$src") <(sed 's/\r$//' "$root/$dst") || { echo "Politica divergente: $dst"; exit 1; }
done
mapfile -t target < <(awk '{sub(/\r$/, "")} NF && $1 !~ /^#/ {print $1}' "$project/packages/base.txt" "$project/packages/gnome.txt" | sort -u)
[[ ${#target[@]} -gt 0 ]]
for atom in "${target[@]}"; do
    [[ $atom =~ ^[a-zA-Z0-9_+.-]+/[a-zA-Z0-9_+.-]+$ ]]
    case "$atom" in kde-plasma/*|kde-apps/*|app-admin/calamares|app-misc/calamares-gentoo-livecd|*/sddm) echo "Atom indevido: $atom"; exit 1;; esac
done
printf '%s\n' "${target[@]}" > "$work/target-atoms.txt"
export LC_ALL=C
printf 'ROOT_GNOME=%s\nWORK=%s\nSNAPSHOT=%s\n' "$root" "$work" "$snapshot"
unshare --mount --propagation private bash -s -- "$root" "${target[@]}" <<'NS'
set -euo pipefail
root=$1; shift
mount -t proc -o nosuid,nodev,noexec proc "$root/proc"
mount -t sysfs -o ro,nosuid,nodev,noexec sysfs "$root/sys"
mount -t tmpfs -o mode=755,nosuid tmpfs "$root/dev"
for dev in null zero random urandom tty; do
    touch "$root/dev/$dev"; mount --bind "/dev/$dev" "$root/dev/$dev"
done
ln -s /proc/self/fd "$root/dev/fd"
ln -s /proc/self/fd/0 "$root/dev/stdin"
ln -s /proc/self/fd/1 "$root/dev/stdout"
ln -s /proc/self/fd/2 "$root/dev/stderr"
mkdir -p "$root/dev/shm" "$root/dev/pts"
mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs "$root/dev/shm"
mount -t devpts -o newinstance,ptmxmode=0666,mode=0620,nosuid,noexec devpts "$root/dev/pts"
ln -s pts/ptmx "$root/dev/ptmx"
mount -t tmpfs -o mode=755,nosuid,nodev tmpfs "$root/run"
# Temporarily provide working DNS, restore even if Portage fails.
backup="$root/etc/resolv.conf.prata-g04-backup"
[[ ! -e $backup && ! -L $backup ]] || { echo 'Backup DNS anterior encontrado: revisar antes de retomar'; exit 1; }
had_dns=0
if [[ -e $root/etc/resolv.conf || -L $root/etc/resolv.conf ]]; then
    mv "$root/etc/resolv.conf" "$backup"; had_dns=1
fi
restore_dns() {
    rm -f -- "$root/etc/resolv.conf"
    if (( had_dns )); then mv -- "$backup" "$root/etc/resolv.conf"; fi
}
trap restore_dns EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
chroot "$root" /bin/bash -c 'test -r <(echo ok)'
opts=(--verbose --update --deep --newuse --usepkg=n --getbinpkg=n --autounmask=n --backtrack=100 --color=n)
printf '\n=== REVALIDAR PLANO TARGET ===\n'
chroot "$root" emerge --pretend "${opts[@]}" @world "$@"
printf '\n=== COMPILAR GNOME TARGET ===\n'
# Sem --oneshot: os atoms de destino devem fazer parte do world.
chroot "$root" env LC_ALL=C.UTF-8 emerge --ask=n --buildpkg=y --quiet-build=y "${opts[@]}" @world "$@"
chroot "$root" emerge --pretend "${opts[@]}" @world "$@"
NS
printf '\n=== VERIFICAR COMPOSICAO ===\n'
for atom in "${target[@]}" gnome-base/gnome-shell; do
    compgen -G "$root/var/db/pkg/$atom-[0-9]*" >/dev/null || { echo "Pacote ausente: $atom"; exit 1; }
done
[[ -x $root/usr/bin/gnome-shell && -x $root/usr/lib/systemd/systemd && -f $root/usr/lib/systemd/system/gdm.service ]]
for pattern in 'kde-plasma/*' 'kde-apps/*' '*/sddm-[0-9]*' 'app-admin/calamares-[0-9]*' 'app-misc/calamares-gentoo-livecd-[0-9]*'; do
    if compgen -G "$root/var/db/pkg/$pattern" >/dev/null; then echo "Pacote inesperado: $pattern"; exit 1; fi
done
# Keep build root intact for later Live derivation. Package a sanitized copy only.
stage=$work/stage
mkdir "$stage"
rsync -aHAXx --numeric-ids \
    --exclude='/boot/*' --exclude='/home/*' --exclude='/root/*' \
    --exclude='/tmp/*' --exclude='/var/tmp/*' --exclude='/var/cache/*' --exclude='/var/log/*' \
    --exclude='/dev/*' --exclude='/proc/*' --exclude='/sys/*' --exclude='/run/*' \
    --exclude='/usr/lib/modules/*' --exclude='/etc/machine-id' --exclude='/var/lib/dbus/machine-id' \
    --exclude='/var/lib/systemd/random-seed' --exclude='/etc/ssh/ssh_host_*' \
    --exclude='/etc/portage/gnupg/*' --exclude='/etc/NetworkManager/system-connections/*' \
    --exclude='/var/lib/NetworkManager/*' --exclude='/var/lib/portage/elog/*' \
    "$root/" "$stage/"
if awk -F: '$3>=1000 && $3<65534 {print "Conta comum inesperada: "$1; bad=1} END{exit !bad}' "$stage/etc/passwd"; then exit 1; fi
# Lock root; Calamares must create the final user and filesystem configuration.
chroot "$stage" usermod -p '!' root
rm -f "$stage/etc/resolv.conf" "$stage/etc/machine-id" "$stage/etc/fstab"
ln -s /run/systemd/resolve/stub-resolv.conf "$stage/etc/resolv.conf"
install -d "$stage/var/lib/dbus"
ln -s /etc/machine-id "$stage/var/lib/dbus/machine-id"
: > "$stage/etc/machine-id"
: > "$stage/etc/fstab"
printf 'gentoo-prata\n' > "$stage/etc/hostname"
# Keep generic network and journal policies; no desktop customization.
install -Dm644 "$project/config/network/NetworkManager.conf" "$stage/etc/NetworkManager/conf.d/10-resolved.conf"
install -Dm644 "$project/config/systemd/journal.conf" "$stage/etc/systemd/journald.conf.d/10-limits.conf"
systemctl --root="$stage" set-default graphical.target
systemctl --root="$stage" enable gdm.service NetworkManager.service systemd-resolved.service
# Do not enable SSH server in the installed target.
systemctl --root="$stage" disable sshd.service
systemctl --root="$stage" is-enabled gdm.service NetworkManager.service systemd-resolved.service
install -d "$stage/usr/share/prata" "$work/releases"
manifest=$stage/usr/share/prata/stage4.manifest
printf 'profile=gnome\ngentoo_profile=%s\ngentoo=%s\nproject_base=%s\nsource_archive_sha256=%s\n' "$profile" "$snapshot" "$revision" "$source_sha" > "$manifest"
find "$stage/var/db/pkg" -mindepth 2 -maxdepth 2 -type d -printf '%P\n' | sort > "$stage/usr/share/prata/installed-packages.txt"
printf '\n=== EMPACOTAR STAGE4 GNOME ===\n'
archive=gentoo-prata-gnome-stage4.tar.zst
tar --numeric-owner --acls --xattrs --xattrs-include='*' -C "$stage" -cf - . | zstd -T4 -8 -o "$work/$archive"
zstd -qt "$work/$archive"
cp "$manifest" "$stage/usr/share/prata/installed-packages.txt" "$work/target-atoms.txt" "$work/releases/"
mv "$work/$archive" "$work/releases/$archive"
(cd "$work/releases"; sha256sum "$archive" > stage4.sha256; sha256sum --strict -c stage4.sha256; cat stage4.sha256; wc -l installed-packages.txt)
printf 'G04_STAGE4_GNOME_OK\nRELEASE=%s/releases\n' "$work"
