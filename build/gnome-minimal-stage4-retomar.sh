#!/usr/bin/env bash
set -euo pipefail
umask 022
[[ $EUID == 0 && $(hostname) == gentoo-builder ]]
root=$1 snapshot=$2 work=$3 revision=$4 source_sha=$5
approved=/var/lib/gentoo-performance/gnome-minimal.XFhCjJta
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
if grep -Fq "$root/" <<< "$mounts" || grep -Fxq "$root" <<< "$mounts"; then echo 'Rootfs possui montagens ativas'; exit 1; fi
avail=$(df -B1 --output=avail "$work" | tail -1 | tr -d ' ')
[[ $avail =~ ^[0-9]+$ && $avail -ge $((35*1024**3)) ]] || { echo 'Menos de 35 GiB livres: ampliar espaco da Builder sem apagar releases anteriores'; exit 1; }
# Bind the build to the exact source and package plan approved in G04 V5.
[[ -d $approved/source && -s $approved/target-atoms-planned.txt ]]
grep -Fxq 'G04_MINIMAL_PLANO_OK' "$approved/preflight.log"
grep -Fxq "ROOT_GNOME=$root" "$approved/preflight.log"
grep -Fxq "SNAPSHOT=$snapshot" "$approved/preflight.log"
for f in packages/base.txt packages/gnome.txt packages/gnome-live.txt config/portage/make.conf config/portage/package.use/base config/portage/package.accept_keywords/gnome manifests/gentoo-repository.lock manifests/gnome-artcraft-files.sha256 build/configure-gnome-flathub.sh; do
    cmp -s <(sed 's/\r$//' "$project/$f") <(sed 's/\r$//' "$approved/source/$f") || { echo "Fonte diferente do plano aprovado: $f"; exit 1; }
done
[[ $(wc -l < "$approved/target-atoms-planned.txt") == 839 ]]
cp "$approved/target-atoms-planned.txt" "$work/approved-atoms.txt"
# Validate installed and planned composition with the same atom parser as V5.
cat > "$work/audit-composition.py" <<'AUDIT'
from pathlib import Path
import re, sys
root, approved, plan = map(Path, sys.argv[1:4])
expected = set(approved.read_text().splitlines())
actual = set()
for p in (root/'var/db/pkg').glob('*/*'):
    if p.is_dir():
        m = re.match(r'(.+?)-(?=\d)', p.name)
        if m: actual.add(p.parent.name+'/'+m[1])
if str(plan) != '-':
    actual.update(re.findall(r'^\[(?:ebuild|binary|nomerge)\s[^]]*\]\s+([\w+.-]+/[\w+.-]+?)-(?=\d)', plan.read_text(errors='replace'), re.M))
forbidden = {'gnome','gnome-core-apps','gnome-extra-apps','gnome-light','cups','cups-filters','sane-backends','sane-frontends','simple-scan','samba','avahi','gnome-remote-desktop','gnome-connections','gnome-shell-extensions','gnome-tour','gnome-calendar','gnome-contacts','gnome-maps','gnome-weather','gnome-music','gnome-photos','gnome-terminal','gnome-clocks','gnome-calculator','gnome-characters','gnome-font-viewer','gnome-system-monitor','gnome-logs','gnome-boxes','gnome-initial-setup','evolution','totem','papers','packagekit','snapd','loupe','snapshot','sddm','calamares','calamares-gentoo-livecd'}
bad = sorted(a for a in actual if a.split('/')[1] in forbidden or a.startswith(('kde-plasma/','kde-apps/')))
extra=sorted(actual-expected); missing=sorted(expected-actual)
if bad or extra or missing:
    raise SystemExit(f'Composicao divergente: proibidos={bad}; extras={extra}; ausentes={missing}')
print(f'COMPOSICAO_MINIMAL_OK: {len(actual)} atoms')
AUDIT
# Confirm that the rootfs still matches the approved policy.
for pair in 'config/portage/package.use/base etc/portage/package.use/prata-base' 'config/portage/make.conf etc/portage/make.conf' 'config/portage/package.accept_keywords/gnome etc/portage/package.accept_keywords/prata-gnome'; do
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
unshare --mount --propagation private bash -s -- "$root" "$work" "${target[@]}" <<'NS'
set -euo pipefail
root=$1; work=$2; shift 2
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
chroot "$root" emerge --pretend "${opts[@]}" @world "$@" | tee "$work/target-plan.log"
python3 "$work/audit-composition.py" "$root" "$work/approved-atoms.txt" "$work/target-plan.log"
printf '\n=== RECUPERAR WEBKITGTK APOS OOM ===\n'
webkit=net-libs/webkit-gtk-2.54.3-r410
webkit_atom="=$webkit::gentoo"
webkit_dir="$root/var/tmp/portage/$webkit"
webkit_ebuild="/var/db/repos/gentoo/net-libs/webkit-gtk/webkit-gtk-2.54.3-r410.ebuild"
if [[ ! -f $root/var/db/pkg/$webkit/CONTENTS ]]; then
    [[ -f $root$webkit_ebuild ]] || { echo 'Ebuild WebKitGTK ausente'; exit 1; }
    if [[ -f $webkit_dir/temp/build.log ]]; then
        cp "$webkit_dir/temp/build.log" "$work/webkit-oom-anterior.log"
    fi
    if [[ -s $webkit_dir/work/webkitgtk-2.54.3_build/build.ninja && -s $webkit_dir/work/webkitgtk-2.54.3_build/.ninja_log ]]; then
        echo 'WEBKIT_WORKDIR_EXISTENTE: tentativa de reaproveitar objetos'
    else
        echo 'WEBKIT_WORKDIR_INCOMPLETO: pode ser necessario recompilar o pacote'
    fi
    # Keep the verified global make.conf untouched. Apply settings to this invocation only.
    effective=$(chroot "$root" env MAKEOPTS=-j4 portageq envvar MAKEOPTS)
    [[ $effective == '-j4' ]] || { echo "MAKEOPTS efetivo inesperado: $effective"; exit 1; }
    features=$(chroot "$root" env 'FEATURES=keepwork -fail-clean' portageq envvar FEATURES)
    [[ " $features " == *' keepwork '* && " $features " != *' fail-clean '* ]] || { echo "FEATURES inesperadas: $features"; exit 1; }
    recovery_opts=(--oneshot --noreplace --jobs=1 --usepkg=n --getbinpkg=n --autounmask=n --backtrack=100 --color=n)
    chroot "$root" env MAKEOPTS=-j4 'FEATURES=keepwork -fail-clean' emerge --pretend --verbose "${recovery_opts[@]}" "$webkit_atom" | tee "$work/webkit-recovery-plan.log"
    python3 - "$work/webkit-recovery-plan.log" <<'CHECK'
import re,sys
from pathlib import Path
s=Path(sys.argv[1]).read_text()
lines=[line for line in s.splitlines() if re.match(r'^\[(?:ebuild|binary)\s',line)]
assert len(lines)==1 and re.match(r'^\[ebuild\s[^]]*\]\s+net-libs/webkit-gtk-2\.54\.3-r410(?=[:\s])',lines[0]), f'Plano de recuperacao inesperado: {lines}'
assert not re.search(r'^\[blocks?\s',s,re.M), 'Bloqueio no plano de recuperacao'
CHECK
    echo 'WEBKIT_RECUPERACAO_J4'
    chroot "$root" env LC_ALL=C.UTF-8 MAKEOPTS=-j4 'FEATURES=keepwork -fail-clean' emerge --ask=n --buildpkg=y --quiet-build=y "${recovery_opts[@]}" "$webkit_atom"
    [[ -f $root/var/db/pkg/$webkit/CONTENTS ]] || { echo 'WebKitGTK nao instalado'; exit 1; }
    echo 'WEBKIT_INSTALADO_OK'
else
    echo 'WEBKIT_JA_INSTALADO_OK'
fi
# Only after successful merge, clean this exact package's temporary build files.
# This releases disk space for the Stage4; installed package and binpkg are retained.
if [[ -d $webkit_dir ]]; then
    [[ -f $root/var/db/pkg/$webkit/CONTENTS && -f $root$webkit_ebuild ]]
    chroot "$root" ebuild "$webkit_ebuild" clean
fi
printf '\n=== REVALIDAR PLANO APOS WEBKITGTK ===\n'
chroot "$root" emerge --pretend "${opts[@]}" @world "$@" | tee "$work/target-plan-after-webkit.log"
python3 "$work/audit-composition.py" "$root" "$work/approved-atoms.txt" "$work/target-plan-after-webkit.log"
printf '\n=== COMPILAR GNOME TARGET ===\n'
# Sem --oneshot: os atoms de destino devem fazer parte do world.
chroot "$root" env LC_ALL=C.UTF-8 emerge --ask=n --buildpkg=y --quiet-build=y "${opts[@]}" @world "$@"
chroot "$root" emerge --pretend "${opts[@]}" @world "$@"
NS
printf '\n=== VERIFICAR COMPOSICAO ===\n'
python3 "$work/audit-composition.py" "$root" "$work/approved-atoms.txt" -
[[ -d $root/var/db/pkg/gnome-base/gnome-shell-50.6 && -d $root/var/db/pkg/gnome-extra/gnome-software-50.4 ]]
for flag in flatpak; do grep -qw -- "$flag" "$root/var/db/pkg/gnome-extra/gnome-software-50.4/USE"; done
for flag in snap firmware; do if grep -qw -- "$flag" "$root/var/db/pkg/gnome-extra/gnome-software-50.4/USE"; then echo "USE inesperada: $flag"; exit 1; fi; done
for pkg in gnome-base/gnome-control-center gnome-base/gnome-settings-daemon; do
    for usefile in "$root/var/db/pkg/$pkg-"[0-9]*/USE; do
        [[ -f $usefile ]]; if grep -qw cups "$usefile"; then echo "CUPS ativo: $pkg"; exit 1; fi
    done
done

for atom in "${target[@]}" gnome-base/gnome-shell; do
    compgen -G "$root/var/db/pkg/$atom-[0-9]*" >/dev/null || { echo "Pacote ausente: $atom"; exit 1; }
done
[[ -x $root/usr/bin/gnome-shell && -x $root/usr/lib/systemd/systemd && -f $root/usr/lib/systemd/system/gdm.service ]]
for pattern in 'kde-plasma/*' 'kde-apps/*' '*/sddm-[0-9]*' 'app-admin/calamares-[0-9]*' 'app-misc/calamares-gentoo-livecd-[0-9]*'; do
    if compgen -G "$root/var/db/pkg/$pattern" >/dev/null; then echo "Pacote inesperado: $pattern"; exit 1; fi
done
# Keep build root intact for later Live derivation. Package a sanitized copy only.
avail=$(df -B1 --output=avail "$work" | tail -1 | tr -d ' ')
[[ $avail =~ ^[0-9]+$ && $avail -ge $((20*1024**3)) ]] || { echo 'Menos de 20 GiB livres para empacotar: ampliar disco e retomar sem recompilar'; exit 1; }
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
# ArtCraft: copy only files individually verified by the approved manifest.
artroot="$base/rootfs/zen3"
artmanifest="$project/manifests/gnome-artcraft-files.sha256"
(cd "$artroot"; sha256sum --strict -c "$artmanifest")
while read -r hash rel; do
    [[ $hash =~ ^[a-f0-9]{64}$ && $rel == ./usr/* && $rel != *'/../'* && $rel != */.. ]]
    [[ -f $artroot/$rel ]]
    [[ ! -e $stage/$rel && ! -L $stage/$rel ]] || { echo "Colisao ArtCraft: $rel"; exit 1; }
    install -D -m "$(stat -Lc '%a' "$artroot/$rel")" "$artroot/$rel" "$stage/$rel"
done < "$artmanifest"
(cd "$stage"; sha256sum --strict -c "$artmanifest")
echo ARTCRAFT_STAGE4_OK
bash "$project/build/configure-gnome-flathub.sh" "$stage"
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
printf 'profile=gnome-minimal\ngentoo_profile=%s\ngentoo=%s\nproject_base=%s\nsource_archive_sha256=%s\n' "$profile" "$snapshot" "$revision" "$source_sha" > "$manifest"
find "$stage/var/db/pkg" -mindepth 2 -maxdepth 2 -type d -printf '%P\n' | sort > "$stage/usr/share/prata/installed-packages.txt"
printf '\n=== EMPACOTAR STAGE4 GNOME ===\n'
archive=gentoo-prata-gnome-minimal-stage4.tar.zst
tar --numeric-owner --acls --xattrs --xattrs-include='*' -C "$stage" -cf - . | zstd -T4 -8 -o "$work/$archive"
zstd -qt "$work/$archive"
cp "$manifest" "$stage/usr/share/prata/installed-packages.txt" "$work/target-atoms.txt" "$work/approved-atoms.txt" "$artmanifest" "$work/releases/"
mv "$work/$archive" "$work/releases/$archive"
(cd "$work/releases"; sha256sum "$archive" > stage4.sha256; sha256sum --strict -c stage4.sha256; cat stage4.sha256; wc -l installed-packages.txt)
printf 'G04_STAGE4_GNOME_MINIMAL_OK\nRELEASE=%s/releases\n' "$work"
