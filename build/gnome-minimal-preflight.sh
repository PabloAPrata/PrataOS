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
missing_atoms=0
for atom in "${target[@]}" "${live[@]}"; do
    if [[ ! $atom =~ ^[a-zA-Z0-9_+.-]+/[a-zA-Z0-9_+.-]+$ ]]; then
        printf "Atom invalido: %q\n" "$atom"; missing_atoms=1; continue
    fi
    if ! compgen -G "$repo/$atom/*.ebuild" >/dev/null; then
        echo "Atom ausente no snapshot: $atom"; missing_atoms=1
    fi
done
(( missing_atoms == 0 )) || exit 1
avail=$(df -B1 --output=avail "$base" | tail -1 | tr -d ' ')
[[ $avail =~ ^[0-9]+$ && $avail -ge $((12*1024**3)) ]] || { echo 'Espaco insuficiente para preflight (12 GiB livres exigidos)'; exit 1; }
root=${1:?Informe rootfs do preflight anterior}
[[ $root =~ ^/var/lib/gentoo-performance/rootfs/gnome-g03\.[a-zA-Z0-9]+$ && -d $root && ! -L $root && $(realpath -e "$root") == "$root" ]]
mounts=$(findmnt -rn -o TARGET)
if grep -Fq "$root/" <<< "$mounts" || grep -Fxq "$root" <<< "$mounts"; then
    echo 'Rootfs com montagens ativas: interrompido'; exit 1
fi
profile=default/linux/amd64/23.0/desktop/gnome/systemd
stage3_sha=$(sha256sum "$archive" | cut -d' ' -f1)
meta="$root/var/lib/prata-gnome-preflight.txt"
[[ -f $meta && ! -L $meta ]]
printf 'profile=%s\nsnapshot=%s\nstage3_sha256=%s\n' "$profile" "$lock" "$stage3_sha" | cmp - "$meta"
[[ $(readlink "$root/etc/portage/make.profile") == "/var/db/repos/gentoo/profiles/$profile" ]]
# The previous run only resolved dependencies; reject a root with GNOME or
# Evince/Sushi already installed rather than removing anything.
for cp in gnome-base/gnome-shell app-text/evince gnome-extra/sushi gnome-extra/gnome-software app-admin/calamares; do
    if compgen -G "$root/var/db/pkg/$cp-[0-9]*" >/dev/null; then
        echo "Rootfs nao esta limpo: $cp"; exit 1
    fi
done
printf 'ROOT_GNOME=%s\nSNAPSHOT=%s\n' "$root" "$lock"
printf '%s  %s\n' "$stage3_sha" "$archive"
[[ -x $root/bin/bash && -d $root/etc/portage && -x $root/usr/bin/emerge ]]
mkdir -p "$root/var/db/repos/gentoo"
[[ $(awk 'NR==1{print $1}' "$root/var/db/repos/gentoo/metadata/timestamp.commit") == "$lock" ]]
# Respect the Stage3 profile family and ABI; don't select an arbitrary numeric eselect index.
current=$(readlink "$root/etc/portage/make.profile")
case "$current" in
    */profiles/default/linux/amd64/23.0/systemd|*/profiles/default/linux/amd64/23.0|*/profiles/default/linux/amd64/23.0/desktop/systemd|*/profiles/default/linux/amd64/23.0/desktop/gnome/systemd) family=default/linux/amd64/23.0 ;;
    *) printf 'Perfil Stage3 nao reconhecido: %s\n' "$current"; exit 1 ;;
esac
profile="$family/desktop/gnome/systemd"
awk -v p="$profile" '$1=="amd64" && $2==p && $3=="stable" {ok=1} END{exit !ok}' "$root/var/db/repos/gentoo/profiles/profiles.desc" || { echo "Perfil GNOME systemd estavel nao localizado: $profile"; exit 1; }
[[ -d $root/var/db/repos/gentoo/profiles/$profile ]]
ln -sfn "/var/db/repos/gentoo/profiles/$profile" "$root/etc/portage/make.profile"
sed 's/\r$//' "$project/config/portage/make.conf" > "$root/etc/portage/make.conf"
mkdir -p "$root/etc/portage/package.use" "$root/etc/portage/repos.conf"
sed 's/\r$//' "$project/config/portage/package.use/base" > "$root/etc/portage/package.use/prata-base"
keywords="$project/config/portage/package.accept_keywords/gnome"
[[ -f $keywords && ! -L $keywords ]]
[[ -f $repo/gnome-extra/gnome-software/gnome-software-50.4.ebuild ]]
[[ -f $root/var/db/repos/gentoo/gnome-extra/gnome-software/gnome-software-50.4.ebuild ]]
[[ $(awk 'NF && $1 !~ /^#/ {print}' "$keywords") == '=gnome-extra/gnome-software-50.4 ~amd64' ]]
kwdir="$root/etc/portage/package.accept_keywords"
[[ ! -L $kwdir && ( ! -e $kwdir || -d $kwdir ) ]] || { echo 'package.accept_keywords nao e diretorio regular'; exit 1; }
mkdir -p "$kwdir"
[[ ! -L $kwdir/prata-gnome ]] || exit 1
if [[ -e $kwdir/prata-gnome ]]; then cmp "$keywords" "$kwdir/prata-gnome"; fi
install -m644 "$keywords" "$kwdir/prata-gnome"
echo 'GNOME_SOFTWARE_KEYWORD_OK'
printf '[DEFAULT]\nmain-repo = gentoo\n[gentoo]\nlocation = /var/db/repos/gentoo\nauto-sync = no\n' > "$root/etc/portage/repos.conf/prata-gnome.conf"
printf 'profile=%s\nsnapshot=%s\nstage3_sha256=%s\n' "$profile" "$lock" "$(sha256sum "$archive" | cut -d' ' -f1)" > "$root/var/lib/prata-gnome-preflight.txt"
printf 'PROFILE=%s\n' "$profile"
printf '\n=== ARTCRAFT: VERIFICAR ARQUIVOS DA BASE ANTERIOR ===\n'
artroot="$base/rootfs/zen3"
if [[ -d $artroot ]] && (cd "$artroot"; sha256sum --strict -c "$project/manifests/gnome-artcraft-files.sha256"); then
    echo ARTCRAFT_FONTE_OK
else
    echo 'ARTCRAFT_FONTE_PENDENTE: recuperar release verificada antes de empacotar Stage4'; exit 1
fi
# Private mounts, no physical block devices or host /run.
plans=$(dirname "$project")
unshare --mount --propagation private bash -s -- "$root" "$plans" "${#target[@]}" "${target[@]}" "${live[@]}" <<'NS'
set -euo pipefail
root=$1; plans=$2; count=$3; shift 3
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
rc_target=0; chroot "$root" emerge "${opts[@]}" @world "${target[@]}" 2>&1 | tee "$plans/target-plan.log" || rc_target=$?
printf '\n=== GNOME LIVE + CALAMARES ===\n'
rc_live=0; chroot "$root" emerge "${opts[@]}" @world "${all[@]}" 2>&1 | tee "$plans/live-plan.log" || rc_live=$?
printf '\nPORTAGE_TARGET_RC=%s\nPORTAGE_LIVE_RC=%s\n' "$rc_target" "$rc_live"
if (( rc_target != 0 || rc_live != 0 )); then
    diag=(--pretend --verbose --update --deep --newuse --oneshot --usepkg=n --getbinpkg=n --autounmask=y --autounmask-use=y --autounmask-write=n --autounmask-continue=n --autounmask-backtrack=y --autounmask-keep-keywords=y --autounmask-keep-masks=y --autounmask-license=n --backtrack=100 --color=n)
    if (( rc_target != 0 )); then chroot "$root" emerge "${diag[@]}" @world "${target[@]}" || true; fi
    if (( rc_live != 0 )); then chroot "$root" emerge "${diag[@]}" @world "${all[@]}" || true; fi
    exit 1
fi
NS
printf '\n=== AUDITAR COMPOSICAO PLANEJADA DO TARGET ===\n'
python3 - "$plans/target-plan.log" "$root" <<'AUDIT'
from pathlib import Path
import re,sys
p=Path(sys.argv[1]); root=Path(sys.argv[2])
# Parse CPV from the ebuild/binpkg records; include existing Stage3 VDB.
rx=re.compile(r'^\[(?:ebuild|binary|nomerge)\s[^]]*\]\s+([\w+.-]+/[\w+.-]+?)-(?=\d)',re.M)
planned=set(rx.findall(p.read_text(errors='replace')))
if not planned: raise SystemExit('Nao foi possivel ler o plano Portage')
for entry in (root/'var/db/pkg').glob('*/*'):
    if entry.is_dir():
        m=re.match(r'(.+?)-(?=\d)',entry.name)
        if m: planned.add(entry.parent.name+'/'+m[1])
requested={s.strip() for s in (Path(sys.argv[1]).parent/'source/packages/gnome.txt').read_text().splitlines() if s.strip() and not s.startswith('#')}
missing=requested-planned
if missing: raise SystemExit('Atoms nao identificados no plano: '+', '.join(sorted(missing)))
forbidden={'gnome','gnome-core-apps','gnome-extra-apps','gnome-light','cups','cups-filters','sane-backends','sane-frontends','simple-scan','samba','avahi','gnome-remote-desktop','gnome-connections','gnome-shell-extensions','gnome-tour','gnome-calendar','gnome-contacts','gnome-maps','gnome-weather','gnome-music','gnome-photos','gnome-terminal','gnome-clocks','gnome-calculator','gnome-characters','gnome-font-viewer','gnome-system-monitor','gnome-logs','gnome-boxes','gnome-initial-setup','evolution','totem','papers','packagekit','snapd','loupe','snapshot','sddm','calamares','calamares-gentoo-livecd'}
exceptions={'modemmanager','geoclue','evolution-data-server','colord','gnome-online-accounts','libwacom'}
found=sorted(a for a in planned if a.split('/')[1] in forbidden or a.startswith(('kde-plasma/','kde-apps/')))
print('Atoms distintos (plano e Stage3):',len(planned))
for a in sorted(planned):
    if a.split('/')[1] in exceptions: print('DEPENDENCIA A REVISAR:',a)
(Path(sys.argv[1]).parent/'target-atoms-planned.txt').write_text('\n'.join(sorted(planned))+'\n')
if found:
    for a in found: print('PACOTE INDESEJADO:',a)
    raise SystemExit('Composicao ainda nao aprovada; nao compilar')
print('PLANO_TARGET_MINIMAL_OK')
print('GNOME_SOFTWARE_FLATPAK_PLANEJADO: confirmar USE instalada durante G04')
AUDIT
printf 'G04_MINIMAL_PLANO_OK\nROOT_GNOME=%s\nWORK=%s\n' "$root" "$plans"
