#!/usr/bin/env bash
# G03: rootfs novo a partir do Stage3 assinado; somente resolucao Portage.
set -euo pipefail
umask 022
[[ $EUID == 0 && $(hostname) == gentoo-builder ]] || { echo 'Host incorreto'; exit 1; }
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
base=/var/lib/gentoo-performance
exec 9>"$base/packages.lock"
flock -n 9 || { echo 'Outro build em andamento'; exit 1; }
export LC_ALL=C
lock=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' "$project/manifests/gentoo-repository.lock")
[[ $lock =~ ^[0-9a-f]{40}$ ]]
repo=
for candidate in "$base/rootfs/zen3/var/db/repos/gentoo" /var/db/repos/gentoo; do
    [[ -r $candidate/metadata/timestamp.commit ]] || continue
    if [[ $(awk 'NR==1{print $1}' "$candidate/metadata/timestamp.commit") == "$lock" ]]; then
        repo=$candidate; break
    fi
done
[[ -n $repo ]] || { echo "Snapshot Gentoo fixado nao localizado: $lock"; exit 1; }
archive="$base/sources/stage3-amd64-systemd-20261129T170102Z.tar.xz"
[[ -s $archive && -s $archive.asc && -d $base/keyring ]] || { echo 'Stage3 assinado ou keyring Gentoo original ausente. Nao usarei rootfs KDE.'; exit 1; }
key=13EBBDBEDE7A12775DFDB1BABB572E0E2D182910
status=$(gpg --batch --no-auto-key-retrieve --homedir "$base/keyring" --status-fd 1 --verify "$archive.asc" "$archive")
awk -v key="$key" '$1=="[GNUPG:]" && $2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END{exit !ok}' <<< "$status" || { echo 'Assinatura Gentoo inesperada'; exit 1; }
# Confirm direct package names against the locked repository, not a live mirror.
mapfile -t target < <(awk '{sub(/\r$/, "")} NF && $1 !~ /^#/ {print $1}' "$project/packages/base.txt" "$project/packages/gnome.txt")
mapfile -t live < <(awk '{sub(/\r$/, "")} NF && $1 !~ /^#/ {print $1}' "$project/packages/gnome-live.txt")
[[ ${#target[@]} -gt 0 && ${#live[@]} -gt 0 ]] || { echo 'Lista de pacotes vazia'; exit 1; }
for atom in "${target[@]}" "${live[@]}"; do
    [[ $atom =~ ^[a-zA-Z0-9_+.-]+/[a-zA-Z0-9_+.-]+$ ]] || { printf "Atom invalido: %q\n" "$atom"; exit 1; }
    compgen -G "$repo/$atom/*.ebuild" >/dev/null || { echo "Atom ausente no snapshot: $atom"; exit 1; }
done
avail=$(df -B1 --output=avail "$base" | tail -1 | tr -d ' ')
[[ $avail =~ ^[0-9]+$ && $avail -ge $((12*1024**3)) ]] || { echo 'Espaco insuficiente para preflight (12 GiB livres exigidos)'; exit 1; }
root=$(mktemp -d "$base/rootfs/gnome-g03.XXXXXXXX")
chmod 755 "$root"
printf 'ROOT_GNOME=%s\nSNAPSHOT=%s\n' "$root" "$lock"
sha256sum "$archive"
tar -xpf "$archive" --xattrs --xattrs-include='*.*' --numeric-owner -C "$root"
[[ -x $root/bin/bash && -d $root/etc/portage && -x $root/usr/bin/emerge ]]
mkdir -p "$root/var/db/repos/gentoo"
rsync -a "$repo/" "$root/var/db/repos/gentoo/"
[[ $(awk 'NR==1{print $1}' "$root/var/db/repos/gentoo/metadata/timestamp.commit") == "$lock" ]]
# Respect the Stage3 profile family and ABI; don't select an arbitrary numeric eselect index.
current=$(readlink "$root/etc/portage/make.profile")
case "$current" in
    */profiles/default/linux/amd64/23.0/systemd|*/profiles/default/linux/amd64/23.0|*/profiles/default/linux/amd64/23.0/desktop/systemd) family=default/linux/amd64/23.0 ;;
    *) printf 'Perfil Stage3 nao reconhecido: %s\n' "$current"; exit 1 ;;
esac
profile="$family/desktop/gnome/systemd"
awk -v p="$profile" '$1=="amd64" && $2==p && $3=="stable" {ok=1} END{exit !ok}' "$root/var/db/repos/gentoo/profiles/profiles.desc" || { echo "Perfil GNOME systemd estavel nao localizado: $profile"; exit 1; }
[[ -d $root/var/db/repos/gentoo/profiles/$profile ]]
ln -sfn "/var/db/repos/gentoo/profiles/$profile" "$root/etc/portage/make.profile"
install -m644 "$project/config/portage/make.conf" "$root/etc/portage/make.conf"
mkdir -p "$root/etc/portage/package.use" "$root/etc/portage/repos.conf"
install -m644 "$project/config/portage/package.use/base" "$root/etc/portage/package.use/prata-base"
printf '[DEFAULT]\nmain-repo = gentoo\n[gentoo]\nlocation = /var/db/repos/gentoo\nauto-sync = no\n' > "$root/etc/portage/repos.conf/prata-gnome.conf"
printf 'profile=%s\nsnapshot=%s\nstage3_sha256=%s\n' "$profile" "$lock" "$(sha256sum "$archive" | cut -d' ' -f1)" > "$root/var/lib/prata-gnome-preflight.txt"
printf 'PROFILE=%s\n' "$profile"
# Private mounts, no physical block devices or host /run.
unshare --mount --propagation private bash -s -- "$root" "${#target[@]}" "${target[@]}" "${live[@]}" <<'NS'
set -euo pipefail
root=$1; count=$2; shift 2
all=("$@"); target=("${all[@]:0:count}")
mount -t proc -o nosuid,nodev,noexec proc "$root/proc"
mount -t sysfs -o ro,nosuid,nodev,noexec sysfs "$root/sys"
mount -t tmpfs -o mode=755,nosuid tmpfs "$root/dev"
for dev in null zero random urandom tty; do
    touch "$root/dev/$dev"
    mount --bind "/dev/$dev" "$root/dev/$dev"
done
ln -s /proc/self/fd "$root/dev/fd"
ln -s /proc/self/fd/0 "$root/dev/stdin"
ln -s /proc/self/fd/1 "$root/dev/stdout"
ln -s /proc/self/fd/2 "$root/dev/stderr"
mkdir -p "$root/dev/shm"
mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs "$root/dev/shm"
chroot "$root" /bin/bash -c 'test -r <(echo ok)'
opts=(--pretend --verbose --update --deep --newuse --oneshot --usepkg=n --getbinpkg=n --autounmask=n --backtrack=100 --color=n)
printf '\n=== GNOME TARGET (SEM CALAMARES) ===\n'
rc_target=0; chroot "$root" emerge "${opts[@]}" @world "${target[@]}" || rc_target=$?
printf '\n=== GNOME LIVE + CALAMARES ===\n'
rc_live=0; chroot "$root" emerge "${opts[@]}" @world "${all[@]}" || rc_live=$?
printf '\nPORTAGE_TARGET_RC=%s\nPORTAGE_LIVE_RC=%s\n' "$rc_target" "$rc_live"
[[ $rc_target == 0 && $rc_live == 0 ]]
NS
printf 'G03_RESOLUCAO_OK\nROOT_GNOME=%s\n' "$root"
