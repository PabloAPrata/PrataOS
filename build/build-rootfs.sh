#!/usr/bin/env bash
# Constroi um rootfs inicial isolado. Executar apenas na Gentoo Builder.
set -euo pipefail
umask 022
base=/var/lib/gentoo-performance
root="$base/rootfs/zen3"
cache="$base/sources"
keyring="$base/keyring"
stamp=20261129T170102Z
archive="stage3-amd64-systemd-${stamp}.tar.xz"
url="https://distfiles.gentoo.org/releases/amd64/autobuilds/${stamp}/${archive}"
source_dir=${1:?Informe o diretorio do projeto no filesystem Linux da Builder}
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
[[ -r "$source_dir/config/portage/make.conf" && -r "$source_dir/config/portage/package.use/base" ]]
[[ -d /var/db/repos/gentoo/profiles && -f /var/db/repos/gentoo/metadata/timestamp.chk ]]
[[ ! -e "$root" ]] || { echo 'Rootfs ja existe; nao sera sobrescrito.' >&2; exit 1; }
mkdir -p "$cache" "$keyring" "$(dirname "$root")"
chmod 700 "$keyring"
gpg --batch --homedir "$keyring" --keyserver hkps://keys.gentoo.org --recv-keys 13EBBDBEDE7A12775DFDB1BABB572E0E2D182910
curl --fail --location --silent --show-error --retry 3 -o "$cache/$archive.part" "$url"
curl --fail --location --silent --show-error --retry 3 -o "$cache/$archive.asc" "$url.asc"
gpg --batch --homedir "$keyring" --verify "$cache/$archive.asc" "$cache/$archive.part"
mv "$cache/$archive.part" "$cache/$archive"
mkdir "$root"
tar xpf "$cache/$archive" --xattrs-include='*.*' --numeric-owner -C "$root"
mkdir -p "$root/var/db/repos/gentoo" "$root/var/lib/gentoo-performance"
rsync -a --delete /var/db/repos/gentoo/ "$root/var/db/repos/gentoo/"
install -m 644 "$source_dir/config/portage/make.conf" "$root/etc/portage/make.conf"
mkdir -p "$root/etc/portage/package.use"
install -m 644 "$source_dir/config/portage/package.use/base" "$root/etc/portage/package.use/base"
ln -sfn /usr/share/zoneinfo/America/Sao_Paulo "$root/etc/localtime"
printf 'LANG=pt_BR.UTF-8\n' > "$root/etc/locale.conf"
printf 'pt_BR.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n' > "$root/etc/locale.gen"
printf '%s\n' gentoo-performance > "$root/etc/hostname"
{
  printf 'stage=%s\n' "$archive"
  printf 'stage_sha256='; sha256sum "$cache/$archive" | cut -d ' ' -f 1
  printf 'gentoo_snapshot='; cat /var/db/repos/gentoo/metadata/timestamp.chk
  printf 'builder_kernel='; uname -r
  printf 'builder_gcc='; gcc -dumpfullversion
  printf 'project_commit='; git -C "$source_dir" rev-parse HEAD 2>/dev/null || printf 'uncommitted\n'
} > "$root/var/lib/gentoo-performance/bootstrap-manifest.txt"
printf 'Rootfs criado: %s\n' "$root"
