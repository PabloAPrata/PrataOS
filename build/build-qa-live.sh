#!/usr/bin/env bash
# build-qa-live.sh — monta uma ISO Live gráfica de QA do PrataOS.
#
# A mídia QA Live é um artefato SEPARADO das ISOs de produção
# (Core/Recovery/Full). Não a substitui e não a modifica.
#
# Reaproveita, sem recompilar:
#   - Stage 4 Core original de 2026-12-04 (pinned, via PRATA_QA_LIVE_STAGE4)
#   - Payload /prata/ original (4 arquivos + SHA256SUMS, pinned)
#   - Kernel K0 (pinned, via PRATA_QA_LIVE_K0)
#   - Engine Rust de QA (pinned, via PRATA_QA_LIVE_ENGINE)
#   - Pacote de confiança QA (pinned, via PRATA_QA_LIVE_TRUST)
#   - Cliente Python de QA (tests/engine/check-core-system-dbus.py, pinned)
#   - Binários Polkit homologados (overlay exclusivo do Live, não do payload)
#   - Configurações D-Bus/Polkit do instalador (installer/interfaces/)
#
# Boot: K0, graphical.target, SDDM + agente Polkit, usuário plasmaqa
# (temporário, sem privilégios administrativos) com sessão autologin.
# Console serial (ttyS0) com autologin root: o operador define a senha de
# root e inicia/para o Engine — a ISO não embute senha. O getty@tty1
# física é encerrada pelo Display Manager e não é usada.
#
# Este script NÃO é executado por este documento: ele é um artefato de build.
# A execução exige a Builder (root, hostname gentoo-builder) e autorização
# explícita do operador.
set -euo pipefail
umask 022

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$project/build/boot-splash.sh"
source "$project/build/plasma-branding.sh"
source "$project/build/polkit-fix.sh"
base=/var/lib/gentoo-performance
work=${PRATA_QA_LIVE_WORK:-$base/qa-live}
release=${PRATA_QA_LIVE_RELEASE:-$work/releases}
kernels=${PRATA_QA_LIVE_KERNELS:-$base/kernel/releases}

# Entradas (sobrescrevíveis via env; padrão = Builder).
stage4=${PRATA_QA_LIVE_STAGE4:-$base/media/releases/gentoo-prata-core-stage4.tar.zst}
k0_tar=${PRATA_QA_LIVE_K0:-$kernels/k0.tar.zst}
k1_tar=${PRATA_QA_LIVE_K1:-$kernels/k1.tar.zst}
nvidia_tar=${PRATA_QA_LIVE_NVIDIA:-$base/nvidia-k2/nvidia-k2-595.112.07.tar}
engine_gz=${PRATA_QA_LIVE_ENGINE:?Defina PRATA_QA_LIVE_ENGINE (graphical-system-engine.gz)}
trust_tar=${PRATA_QA_LIVE_TRUST:?Defina PRATA_QA_LIVE_TRUST (core-trust-QA.tar.gz)}
polkit_bundle=${PRATA_QA_LIVE_POLKIT_BUNDLE:?Defina PRATA_QA_LIVE_POLKIT_BUNDLE (componentes.tar.gz homologado)}
client=${PRATA_QA_LIVE_CLIENT:-$project/tests/engine/check-core-system-dbus.py}
dbus_conf=${PRATA_QA_LIVE_DBUS_CONF:-$project/installer/interfaces/dbus/org.prataos.Installer1.conf}
policy=${PRATA_QA_LIVE_POLICY:-$project/installer/interfaces/polkit/org.prataos.installer.policy}
autologin=${PRATA_QA_LIVE_AUTOLOGIN:-$project/config/qa-live/99-prata-qa-live.conf}
engine_unit=${PRATA_QA_LIVE_ENGINE_UNIT:-$project/config/qa-live/99-prata-qa-engine.service}
engine_helper=${PRATA_QA_LIVE_ENGINE_HELPER:-$project/config/qa-live/prata-qa-engine.sh}
installer_scripts=(
    "$project/installer/install-core.sh"
    "$project/installer/storage-layout.sh"
    "$project/installer/core-payload.sh"
)

# Pinned hashes — Stage 4 Core original de 2026-12-04 e payload /prata/.
stage4_sha=cb9f92b57ac195bd577540fda28be65bda9008ae3fe9bfb105161ad166054790
k0_sha=3d0f42a81259c4160b785f59cb181b5f6cf5363a996f139397923bea4fc3327b
k1_sha=00288fd63f187789d2fe856d0fe2dc72bad91e8344e338b51caf3fd1ff1ee817
nvidia_sha=361aea2d9b964fd34771fdaeec7af377fec8b688a87780e3943a85949673efb1
engine_sha=1cbf3fa5775c0d1cc2f40321119b4d2efcc932db7a58b9be79051b0b5f2a6e36
client_sha=ffe69752f8a19ddd3c4fe6a9b148758b66cab2e29149639c363a22990b330aea
trust_sha=2278aab7d4bc4cff71bc7cf2e7de6fcc7d4c6197fe59d508469d4af18613399e
trust_ref=fe84288e11757d799119ebd7b0d40405f6ac9377b4f5f34df5f55e4b418cce86

k0_release=6.18.65-gentoo-dist-bin
qa_user=plasmaqa
qa_uid=1000
qa_gid=1000
qa_home=/home/$qa_user
qa_label=PRATA_QA_LIVE
qa_hostname=prata-qa-live
output=gentoo-performance-qa-live-amd64.iso

# --- Pre-flight ------------------------------------------------------
[[ $EUID == 0 && $(hostname) == gentoo-builder ]] || {
    echo 'build-qa-live.sh: execute na Builder, como root (hostname gentoo-builder).' >&2
    exit 1
}
prata_splash_require_builder "$project"
for file in "$stage4" "$k0_tar" "$k1_tar" "$nvidia_tar" "$engine_gz" "$trust_tar" \
    "$polkit_bundle" "$client" "$dbus_conf" "$policy" "$autologin" "$engine_unit" "$engine_helper" \
    "${installer_scripts[@]}"; do
    [[ -f $file && ! -L $file && -r $file ]] || {
        echo "build-qa-live.sh: arquivo de entrada ausente ou não legível: $file" >&2
        exit 1
    }
done
for cmd in catalyst grub-mkrescue xorriso mksquashfs dracut zstd dmsetup gpgv file nm chroot; do
    command -v "$cmd" >/dev/null || {
        echo "build-qa-live.sh: ferramenta obrigatória ausente: $cmd" >&2
        exit 1
    }
done

# --- Lock -------------------------------------------------------------
exec 9>/var/lib/gentoo-performance/qa-live.lock
flock -n 9 || {
    echo 'build-qa-live.sh: outro build de mídia QA em andamento.' >&2
    exit 1
}

# --- Espaço disponível ------------------------------------------------
mkdir -p "$work"
space_avail=$(df -B1 --output=avail "$work" | tail -1 | tr -d ' ')
need=$((35 * 1024**3))
if [[ ! $space_avail =~ ^[0-9]+$ ]] || [[ $space_avail -lt $need ]]; then
    echo "build-qa-live.sh: espaço insuficiente em $work ($space_avail bytes, mínimo $need)." >&2
    exit 1
fi

# --- Integridade (pinned) ----------------------------------------------
printf '%s  %s\n' "$stage4_sha" "$stage4" | sha256sum --strict -c -
printf '%s  %s\n' "$k0_sha" "$k0_tar" | sha256sum --strict -c -
printf '%s  %s\n' "$k1_sha" "$k1_tar" | sha256sum --strict -c -
printf '%s  %s\n' "$nvidia_sha" "$nvidia_tar" | sha256sum --strict -c -
printf '%s  %s\n' "$engine_sha" "$engine_gz" | sha256sum --strict -c -
printf '%s  %s\n' "$trust_sha" "$trust_tar" | sha256sum --strict -c -
printf '%s  %s\n' "$client_sha" "$client" | sha256sum --strict -c -

# --- Cleanup (trap) ----------------------------------------------------
trust_stage=
trust_ref_tmp=
engine_tmp=
stage=
cleanup() {
    if [[ -n $stage ]]; then rm -rf -- "$stage"; fi
    if [[ -n $trust_stage ]]; then rm -rf -- "$trust_stage"; fi
    if [[ -n $trust_ref_tmp ]]; then rm -f -- "$trust_ref_tmp"; fi
    if [[ -n $engine_tmp ]]; then rm -f -- "$engine_tmp"; fi
}
trap cleanup EXIT

# --- Trust reference (assinada de QA, preservada) ----------------------
trust_stage=$(mktemp -d /var/tmp/prata-qa-trust.XXXXXXXX)
tar -xzf "$trust_tar" -C "$trust_stage"
[[ -s $trust_stage/core-manifest.ref && -s $trust_stage/core-manifest.ref.sig && -s $trust_stage/releases.gpg ]] || {
    echo 'build-qa-live.sh: pacote de confiança QA ausente ou incompleto.' >&2
    exit 1
}
trust_ref_tmp=$(mktemp /var/tmp/prata-qa-ref.XXXXXXXX)
printf 'PRATA_CORE_MANIFEST_V1\t%s\n' "$trust_ref" > "$trust_ref_tmp"
cmp -s "$trust_ref_tmp" "$trust_stage/core-manifest.ref" || {
    echo 'build-qa-live.sh: a referência QA não corresponde ao manifesto pinned.' >&2
    exit 1
}
# Validação da assinatura com gpgv (mesma invocação do preflight do Engine).
gpgv --weak-digest SHA1 --keyring "$trust_stage/releases.gpg" -- \
    "$trust_stage/core-manifest.ref.sig" - < "$trust_stage/core-manifest.ref"

# --- Engine de QA -----------------------------------------------------
engine_tmp=$(mktemp /var/tmp/prata-qa-engine.XXXXXXXX)
gzip -dc "$engine_gz" > "$engine_tmp"
file -b "$engine_tmp" | grep -q 'ELF' || {
    echo 'build-qa-live.sh: a saída descompactada do Engine não é um ELF.' >&2
    exit 1
}

# --- Stage ------------------------------------------------------------
stage=$(mktemp -d "$work/qa-live.XXXXXXXX")
root=$stage/root
boot=$stage/boot
mkdir -p "$root" "$boot" "$release"
[[ ! -e $release/$output && ! -L $release/$output ]] || {
    echo 'build-qa-live.sh: ISO QA de destino já existe; recusando sobrescrever.' >&2
    exit 1
}

# --- Boot tree básico + payload (fail fast antes do squashfs) ─────────
tree=$boot/$qa_label
install -d "$tree/boot/grub" "$tree/LiveOS" "$tree/prata"
cp -a --reflink=auto "$stage4" "$tree/prata/gentoo-prata-core-stage4.tar.zst"
cp -a --reflink=auto "$k0_tar" "$tree/prata/k0.tar.zst"
cp -a --reflink=auto "$k1_tar" "$tree/prata/k1.tar.zst"
cp -a --reflink=auto "$nvidia_tar" "$tree/prata/nvidia-k2-595.112.07.tar"
(cd "$tree/prata" && sha256sum gentoo-prata-core-stage4.tar.zst k0.tar.zst k1.tar.zst nvidia-k2-595.112.07.tar > SHA256SUMS)
# O manifesto canônico do payload deve corresponder exatamente à referência assinada.
source "$project/installer/core-payload.sh"
payload_manifest=$(prata_core_manifest "$tree/prata" release) || {
    echo 'build-qa-live.sh: manifesto canônico do payload inválido.' >&2
    exit 1
}
prata_core_verify_files "$tree/prata" "$payload_manifest"
payload_digest=$(prata_core_manifest_digest "$payload_manifest")
[[ $payload_digest == "$trust_ref" ]] || {
    echo 'build-qa-live.sh: o payload não corresponde à referência assinada QA.' >&2
    exit 1
}

# --- Extração do Stage 4 original (sem recompilar) ----------------------
tar --numeric-owner --xattrs --xattrs-include='*' -xpf "$stage4" -C "$root"
[[ -x $root/usr/lib/systemd/systemd && -x $root/usr/bin/startplasma-wayland ]] || {
    echo 'build-qa-live.sh: Stage 4 sem systemd/startplasma-wayland.' >&2
    exit 1
}
[[ -x $root/usr/bin/sddm && -x $root/usr/libexec/polkit-kde-authentication-agent-1 ]] || {
    echo 'build-qa-live.sh: Stage 4 sem SDDM/agente Polkit.' >&2
    exit 1
}
# python-dbus no rootfs (cliente de QA).
[[ -d $root/usr/lib/python3.14/site-packages/dbus ]] || {
    echo 'build-qa-live.sh: Stage 4 sem python-dbus.' >&2
    exit 1
}
# Sem contas de usuário comum no rootfs original (mesma regra do build-stage4.sh).
if awk -F: '$3>=1000 && $3<65534 {found=1} END {exit !found}' "$root/etc/passwd"; then
    echo 'build-qa-live.sh: Stage 4 contém conta de usuário comum — recusado.' >&2
    exit 1
fi

# Correct only the graphical live root, never the pinned /prata payload.
prata_polkit_overlay_qa "$root" "$polkit_bundle" "$stage"
# Brand only the extracted graphical Live root; keep the signed payload intact.
prata_plasma_branding_install "$project" "$root"
prata_plasma_desktop_install "$project" "$root"

# --- Configuração do Live QA ------------------------------------------
# Target gráfico + SDDM (Stage 4 já define isso; idempotente).
systemctl --root="$root" set-default graphical.target
systemctl --root="$root" enable sddm.service
systemctl --root="$root" disable sshd.service systemd-networkd.service 2>/dev/null || true

# Usuário temporário de QA — SEM privilégios administrativos.
# Sem grupo wheel, sem sudo, sem senha. Home vazia e própria.
chroot "$root" groupadd -g "$qa_gid" "$qa_user"
chroot "$root" useradd -u "$qa_uid" -g "$qa_gid" -N -m \
    -d "$qa_home" -s /bin/bash -c 'QA plasma user' -p '!' "$qa_user"
chroot "$root" usermod -p '!' root
chmod 750 "$root$qa_home"
[[ $(chroot "$root" id -G "$qa_user") == "$qa_gid" ]] || {
    echo 'build-qa-live.sh: usuário QA possui grupos adicionais inesperados.' >&2
    exit 1
}

# Autologin do usuário QA (sessão sem senha).
install -Dm644 "$autologin" "$root/etc/sddm.conf.d/99-prata-qa-live.conf"

# Console serial com autologin root (sobrevive a SDDM; getty@tty1 é
# encerrada pelo Display Manager). A ISO NÃO embute senhas: o root nasce sem
# senha (! no shadow) e o operador define uma na console serial para
# autenticar no diálogo Polkit (auth_admin) e ao iniciar o Engine.
install -d "$root/etc/systemd/system/serial-getty@ttyS0.service.d"
cat > "$root/etc/systemd/system/serial-getty@ttyS0.service.d/prata-qa-live.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
EOF
systemctl --root="$root" enable serial-getty@ttyS0.service
# polkitd não é habilitado no Stage 4; o QA exige o daemon para o diálogo.
install -d "$root/etc/systemd/system/multi-user.target.wants"
ln -sfn /usr/lib/systemd/system/polkit.service "$root/etc/systemd/system/multi-user.target.wants/polkit.service"

# Engine de QA (root) + cliente + D-Bus + política + trust (root-controlled).
install -d -m755 -o 0 -g 0 "$root/usr/lib/prata-installer"
install -d -m755 -o 0 -g 0 "$root/usr/share/prata-installer/trust" "$root/usr/share/prata-installer/qa"
install -m700 -o 0 -g 0 "$engine_tmp" "$root/usr/lib/prata-installer/engine"
install -m644 -o 0 -g 0 "$client" "$root/usr/share/prata-installer/qa/check-core-system-dbus.py"
install -Dm644 -o 0 -g 0 "$dbus_conf" "$root/etc/dbus-1/system.d/org.prataos.Installer1.conf"
install -Dm644 -o 0 -g 0 "$policy" "$root/usr/share/polkit-1/actions/org.prataos.installer.policy"
# Scripts instaladores esperados pelo Engine (/usr/lib/prata-installer/).
install -m755 -o 0 -g 0 "$project/installer/install-core.sh" "$project/installer/storage-layout.sh" "$root/usr/lib/prata-installer/"
install -m644 -o 0 -g 0 "$project/installer/core-payload.sh" "$root/usr/lib/prata-installer/"
# Unidade e helper do Engine (inicialização privilegiada).
install -m644 -o 0 -g 0 "$engine_unit" "$root/usr/lib/systemd/system/prata-qa-engine.service"
install -Dm755 -o 0 -g 0 "$engine_helper" "$root/usr/local/sbin/prata-qa-engine"
# Trust reference (assinada de QA, preservada).
tar -xzf "$trust_tar" -C "$root/usr/share/prata-installer/trust"
chmod 644 "$root/usr/share/prata-installer/trust/core-manifest.ref" \
    "$root/usr/share/prata-installer/trust/core-manifest.ref.sig" \
    "$root/usr/share/prata-installer/trust/releases.gpg"

# Engine de QA (auto-start como root; o operador pode controlar o serviço).
systemctl --root="$root" enable prata-qa-engine.service

# Identidade (sem identidade da Builder).
printf '%s\n' "$qa_hostname" > "$root/etc/hostname"
rm -f -- "$root/etc/machine-id" "$root/var/lib/dbus/machine-id" "$root/var/lib/systemd/random-seed"
truncate -s0 "$root/etc/machine-id"
install -d -m755 -o 0 -g 0 "$root/var/lib/dbus"
ln -sfn /etc/machine-id "$root/var/lib/dbus/machine-id"
truncate -s0 "$root/etc/fstab"

# --- Kernel K0 ----------------------------------------------------------
mkdir -p "$stage/k0.tmp"
zstd -dc "$k0_tar" | tar -xf - -C "$stage/k0.tmp"
[[ -f $stage/k0.tmp/boot/vmlinuz && -s $stage/k0.tmp/boot/vmlinuz ]] || {
    echo 'build-qa-live.sh: K0 sem boot/vmlinuz.' >&2
    exit 1
}
(cd "$stage/k0.tmp" && sha256sum --strict -c SHA256SUMS)
cp -a "$stage/k0.tmp/usr/lib/modules" "$root/usr/lib/"

prata_splash_install_live "$project" "$root"

# --- Initramfs (dracut) -------------------------------------------------
mkdir -p "$stage/dracut.conf.d"
dracut --conf /dev/null --confdir "$stage/dracut.conf.d" --no-hostonly --no-hostonly-cmdline \
    --reproducible --kmoddir "$stage/k0.tmp/usr/lib/modules/$k0_release" --no-early-microcode \
    --add 'dmsquash-live bash btrfs plymouth' \
    --add-drivers 'isofs squashfs loop overlay sr_mod ahci mptspi vmw_pvscsi usb-storage uas xhci_pci' \
    "$stage/live-initramfs.img" "$k0_release"
lsinitrd -m "$stage/live-initramfs.img" | grep -Fx dmsquash-live
prata_splash_check_initramfs "$project" "$stage/live-initramfs.img"

# --- Squashfs (rootfs read-only + overlay) ------------------------------
mksquashfs "$root" "$stage/squashfs.img" -noappend -comp zstd -processors 4 -quiet

# --- Boot tree (já criado antes do squashfs) ────────────────────────────
cp -a "$stage/k0.tmp/boot/vmlinuz" "$tree/boot/vmlinuz-k0"
cp -a "$stage/live-initramfs.img" "$tree/boot/initramfs-k0-live.img"
cp -a --reflink=auto "$stage/squashfs.img" "$tree/LiveOS/"
cat > "$tree/boot/grub/grub.cfg" <<EOF
set default=0
set timeout=3
set timeout_style=hidden
serial --unit=0 --speed=115200
terminal_input console serial
terminal_output console serial
menuentry 'Gentoo Prata QA Live - Ambiente Plasma Wayland' {
    linux /boot/vmlinuz-k0 root=live:LABEL=$qa_label rd.live.image rd.live.overlay.overlayfs=1 $PRATA_SPLASH_ARGS console=tty0
    initrd /boot/initramfs-k0-live.img
}
menuentry 'PrataOS QA - Diagnostico (texto)' {
    linux /boot/vmlinuz-k0 root=live:LABEL=$qa_label rd.live.image rd.live.overlay.overlayfs=1 $PRATA_DIAGNOSTIC_ARGS
    initrd /boot/initramfs-k0-live.img
}
EOF

# --- Build ISO (Catalyst) ----------------------------------------------
catalyst_create=$(find /usr/share/catalyst -type f -path '*/support/create-iso.sh' -print -quit)
[[ -s $catalyst_create ]] || {
    echo 'build-qa-live.sh: catalyst create-iso.sh ausente.' >&2
    exit 1
}
env clst_shdir="$(dirname "$(dirname "$catalyst_create")")" clst_hostarch=amd64 \
    clst_target_path="$tree" clst_iso_volume_id="$qa_label" \
    bash "$catalyst_create" "$stage/$output"
xorriso -indev "$stage/$output" -report_el_torito plain > "$stage/qa.eltorito" 2>&1
grep -E 'El Torito boot img.*UEFI' "$stage/qa.eltorito"

# --- Publicação (isolada das ISOs de produção) -------------------------
mv -T -n -- "$stage/$output" "$release/$output"
[[ ! -e $stage/$output ]] || {
    echo 'build-qa-live.sh: publicação recusada; destino existente.' >&2
    exit 1
}
(cd "$release" && sha256sum "$output")
