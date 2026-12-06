#!/usr/bin/env bash
# Fase 03: construcao de grupos autorizados, ate o desktop KDE Plasma.
set -euo pipefail
root=/var/lib/gentoo-performance/rootfs/zen3
mode=${1:?Use --pretend ou --build}
group=${2:?Informe o grupo de pacotes}
case "$mode" in --pretend|--build) ;; *) echo 'Modo invalido' >&2; exit 1;; esac
case "$group" in
  toolchain) packages=(sys-devel/binutils sys-devel/gcc sys-libs/glibc llvm-core/llvm dev-lang/rust) ;;
  base) packages=(sys-apps/systemd sys-apps/coreutils app-shells/bash) ;;
  graphics) packages=(media-libs/mesa x11-libs/libdrm dev-libs/wayland media-libs/vulkan-loader x11-base/xwayland) ;;
  multimedia) packages=(media-video/pipewire media-video/wireplumber media-video/ffmpeg) ;;
  desktop) packages=(kde-plasma/plasma-meta kde-apps/konsole kde-apps/dolphin kde-apps/ark kde-plasma/spectacle kde-apps/gwenview kde-plasma/plasma-nm kde-plasma/plasma-pa kde-plasma/kscreen kde-plasma/kinfocenter) ;;
  full)
    # C02.1 — lista declarativa do payload Full (não substituir packages/base.txt).
    # open-vm-tools é EXCLUSIVO do perfil virtual K1: ver full-k1.
    list="$(dirname "${BASH_SOURCE[0]}")/../packages/full-complete.txt"
    [[ -r $list ]] || { echo 'packages/full-complete.txt ausente ou ilegível' >&2; exit 1; }
    packages=($(grep -vE '^\s*(#|$)' "$list"))
    ;;
  full-k1)
    # C02.1 — Full + pacotes exclusivos do perfil virtual K1 (open-vm-tools).
    # NÃO usar no K2 físico.
    list="$(dirname "${BASH_SOURCE[0]}")/../packages/full-complete.txt"
    k1_list="$(dirname "${BASH_SOURCE[0]}")/../packages/full-complete-k1.txt"
    [[ -r $list && -r $k1_list ]] || { echo 'lista Full/K1 ausente ou ilegível' >&2; exit 1; }
    packages=($(grep -vE '^\s*(#|$)' "$list") $(grep -vE '^\s*(#|$)' "$k1_list"))
    ;;
  *) echo 'Grupo nao implementado ou nao autorizado' >&2; exit 1 ;;
esac
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x "$root/bin/bash" ]]
exec 9>/var/lib/gentoo-performance/packages.lock
flock -n 9 || { echo 'Outro build de pacotes em andamento.' >&2; exit 1; }
if [[ $mode == --build ]] && grep -Eq -- '(-march=znver3|target-cpu=znver3)' "$root/etc/portage/make.conf"; then
  flags=$(awk -F: '/^flags[[:space:]]*:/ {print $2; exit}' /proc/cpuinfo)
  for flag in pku monitor monitorx wbnoinvd; do
    [[ " $flags " == *" $flag "* ]] || { echo "Instrucao nao exposta: $flag; build znver3 bloqueado" >&2; exit 1; }
  done
fi
for d in proc sys dev; do mountpoint -q "$root/$d" && { echo "Montagem preexistente: $d" >&2; exit 1; }; done
[[ ! -e "$root/etc/resolv.conf.bootstrap-original" && ! -L "$root/etc/resolv.conf.bootstrap-original" ]]
cleanup() {
  rm -f "$root/etc/resolv.conf"
  if [[ -e "$root/etc/resolv.conf.bootstrap-original" || -L "$root/etc/resolv.conf.bootstrap-original" ]]; then mv "$root/etc/resolv.conf.bootstrap-original" "$root/etc/resolv.conf"; fi
  for d in dev sys proc; do if mountpoint -q "$root/$d"; then umount -R "$root/$d" || echo "Falha ao desmontar $d" >&2; fi; done
}
if [[ -e "$root/etc/resolv.conf" || -L "$root/etc/resolv.conf" ]]; then mv "$root/etc/resolv.conf" "$root/etc/resolv.conf.bootstrap-original"; fi
trap cleanup EXIT
mount -t proc proc "$root/proc"
mount --rbind /sys "$root/sys"; mount --make-rslave "$root/sys"
mount --rbind /dev "$root/dev"; mount --make-rslave "$root/dev"
printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > "$root/etc/resolv.conf"
emerge_options=()
if [[ $group == desktop ]]; then emerge_options+=(--update --newuse --backtrack=100); fi
if [[ $mode == --pretend ]]; then
  chroot "$root" emerge --pretend --verbose --oneshot "${emerge_options[@]}" "${packages[@]}"
else
  chroot "$root" env MAKEOPTS=-j6 CARGO_BUILD_JOBS=4 emerge --oneshot --buildpkg --quiet-build=y "${emerge_options[@]}" "${packages[@]}"
fi
