#!/usr/bin/env bash
set -euo pipefail
umask 077

media=${PRATA_MEDIA:-/run/initramfs/live}
preflight_only=false
from_plan=false
cleanup_pending=false

emit_event() {
    printf 'PRATA_EXECUTOR_V1\t%s\t%s\t%s\n' "$1" "$phase" "$2" >&3
}

set_phase() {
    if $from_plan; then
        phase=$1
        plan_error=$2
        emit_event phase -
    fi
}

cleanup() {
    if mountpoint -q "$root"; then umount -R "$root" || return; fi
    rm -rf -- "$temp"
}

finish_install() {
    local status=$1 cleanup_status=0
    trap - EXIT
    if $cleanup_pending; then cleanup || cleanup_status=$?; fi
    if (( cleanup_status != 0 )); then
        plan_error=cleanup_failed
        printf 'Falha ao limpar as montagens da instalação.\n' >&2
        if (( status == 0 )); then status=$cleanup_status; fi
    fi
    if (( status == 0 )); then
        printf 'Instalação offline concluída. Disco %s, sistema %s, entrada %s.\n' "$disk" "$root_uuid" "$entry"
        if $from_plan; then emit_event done -; fi
    elif $from_plan; then
        emit_event error "$plan_error"
    fi
    exit "$status"
}

case ${1:-} in
    --preflight) preflight_only=true; shift ;;
    --execute-plan-v1|--execute-plan-v2)
        plan_protocol=$1
        set +x
        from_plan=true
        shift
        media=/run/initramfs/live
        exec 3>&1 >&2
        trap 'finish_install "$?"' EXIT
        trap 'plan_error=interrupted; exit 130' INT
        trap 'plan_error=interrupted; exit 143' TERM
        trap 'exit 1' PIPE
        set_phase validate invalid_plan
        ;;
esac
payload=$media/prata
expected_edition=
if [[ $EUID != 0 || ! -d /sys/firmware/efi ]]; then
    plan_error=unsupported_environment
    exit 1
fi
tools=$(dirname -- "$(readlink -e -- "${BASH_SOURCE[0]}")")
source "$tools/core-payload.sh"

if $from_plan; then
    if [[ $plan_protocol == --execute-plan-v2 ]]; then [[ $# == 8 ]]; else [[ $# == 6 ]]; fi
    disk=$1
    expected_size=$2
    expected_sequence=$3
    expected_manifest=$4
    hostname=$5
    user=$6
    full_name=${7-$user}
    keyboard=${8-us}
    profile=virtual
    [[ $disk =~ ^/dev/disk/by-id/[^/[:cntrl:]]+$ && ${disk##*/} != . && ${disk##*/} != .. ]]
    [[ $expected_size =~ ^[1-9][0-9]{0,19}$ && $expected_sequence =~ ^[1-9][0-9]{0,19}$ ]]
    [[ $expected_manifest =~ ^[a-f0-9]{64}$ ]]
elif $preflight_only; then
    [[ $# == 2 || $# == 3 || $# == 4 ]]
    disk=$1
    profile=$2
    expected_manifest=${3-}
    # Existing authenticated preflight callers default to Core; Full is explicit.
    if [[ $# -ge 3 ]]; then
        expected_edition=${4-core}
        [[ $expected_edition == core || $expected_edition == full ]]
    fi
    if [[ $# -ge 3 && ! $expected_manifest =~ ^[a-f0-9]{64}$ ]]; then
        printf 'Informe um SHA-256 de manifesto válido.\n' >&2
        exit 1
    fi
else
    [[ $# == 4 ]]
    disk=$1
    profile=$2
    hostname=$3
    user=$4
    full_name=$user
    keyboard=us
    expected_manifest=
fi
[[ $profile == virtual || $profile == physical ]]
if ! $preflight_only; then
    [[ $hostname =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]]
    [[ $user =~ ^[a-z_][a-z0-9_-]{0,30}$ && $user != root ]]
    [[ -n $full_name && ${#full_name} -le 240 && $full_name != *[,:[:cntrl:]]* && $full_name != [[:space:]]* && $full_name != *[[:space:]] ]]
    case $keyboard in
        br) xkb_layout=br; xkb_variant=; xkb_model=abnt2 ;;
        us) xkb_layout=us; xkb_variant=; xkb_model=pc105 ;;
        us-intl) xkb_layout=us; xkb_variant=intl; xkb_model=pc105 ;;
        *) exit 1 ;;
    esac
fi

nvidia=$PRATA_CORE_NVIDIA
verify_payload() {
    local manifest
    manifest=$(prata_core_manifest "$payload" "$profile") || return 1
    stage4=$(prata_payload_stage4 "$manifest") || return 1
    edition=$(prata_payload_edition "$manifest") || return 1
    [[ -z $expected_edition || $edition == "$expected_edition" ]] || {
        printf 'Edição do payload diferente da referência esperada.\n' >&2
        return 1
    }
    manifest_digest=$(prata_core_manifest_digest "$manifest") || return 1
    if [[ -n $expected_manifest && $manifest_digest != "$expected_manifest" ]]; then
        printf 'O manifesto não corresponde ao SHA-256 esperado.\n' >&2
        return 1
    fi
    prata_core_verify_files "$payload" "$manifest"
}

check_capacity() {
    prata_payload_capacity "$edition" "$1" || {
        printf 'Capacidade insuficiente para a edição %s (Full: mínimo 25 GiB).\n' "$edition" >&2
        return 1
    }
}

if $preflight_only; then
    verify_payload >&2 || { printf 'Payload de instalação inválido.\n' >&2; exit 1; }
    disk_info=$(bash "$tools/storage-layout.sh" inspect "$disk")
    IFS=$'\t' read -r version inspected_size inspected_sequence <<< "$disk_info"
    [[ $version == PRATA_DISK_V1 ]]
    check_capacity "$inspected_size"
    printf 'PRATA_PREFLIGHT_V1\t%s\t%s\n%s\n' "$profile" "$manifest_digest" "$disk_info"
    exit 0
fi

read_password() {
    local first second
    printf 'Senha de %s: ' "$1" >&2
    IFS= read -rs first
    printf '\nRepita a senha de %s: ' "$1" >&2
    IFS= read -rs second
    printf '\n' >&2
    [[ -n $first && $first == "$second" ]] || { echo 'As senhas devem coincidir e conter caracteres.' >&2; return 1; }
    printf '%s' "$first"
}
invalid_plan_input() {
    printf 'Entrada do plano inválida ou incompleta.\n' >&2
    exit 2
}
if $from_plan; then
    # Only the privileged launcher opens this pipe. Records are NUL-terminated.
    unset user_password root_password
    plan_error=media_unavailable
    mount_options=$(findmnt -nro OPTIONS --mountpoint "$media")
    [[ $mount_options != *$'\n'* && ,$mount_options, == *,ro,* ]] || invalid_plan_input
    plan_error=invalid_plan
    [[ -p /proc/self/fd/0 ]] || invalid_plan_input
    LC_ALL=C IFS= read -r -d '' -n 1025 -t 5 confirmation || invalid_plan_input
    [[ $confirmation == "FORMATAR ${disk##*/} $expected_size" ]] || invalid_plan_input
    LC_ALL=C IFS= read -r -d '' -n 1025 -t 5 user_password || invalid_plan_input
    LC_ALL=C IFS= read -r -d '' -n 1025 -t 5 root_password || invalid_plan_input
    if LC_ALL=C IFS= read -r -d '' -n 1 -t 5 extra; then
        invalid_plan_input
    elif [[ $? != 1 ]]; then
        invalid_plan_input
    fi
    LC_ALL=C
    for credential in "$user_password" "$root_password"; do
        [[ -n $credential && ${#credential} -le 1024 && ! $credential =~ [[:cntrl:]] ]] || invalid_plan_input
    done
    unset credential
else
    verify_payload || { printf 'Payload de instalação inválido.\n' >&2; exit 1; }
    disk_info=$(bash "$tools/storage-layout.sh" inspect "$disk")
    IFS=$'\t' read -r version expected_size expected_sequence <<< "$disk_info"
    [[ $version == PRATA_DISK_V1 && $expected_size =~ ^[0-9]+$ && $expected_sequence =~ ^[1-9][0-9]*$ ]]
    check_capacity "$expected_size"
    bash "$tools/storage-layout.sh" plan "$disk"
    printf 'Instalação %s offline, perfil %s, hostname %s, usuário %s.\n' "$edition" "$profile" "$hostname" "$user"
    user_password=$(read_password "$user")
    root_password=$(read_password root)
fi
[[ $user_password != "$root_password" ]] || { echo 'Use senhas distintas para a conta local e root.' >&2; exit 2; }
plan_error=lock_failed
exec 9>>/run/prata-storage-layout.lock
flock -n -E 75 9 || {
    if [[ $? == 75 ]]; then
        plan_error=storage_busy
        printf 'Outra operação de instalação está em execução.\n' >&2
    else
        printf 'Não foi possível obter o bloqueio da instalação.\n' >&2
    fi
    exit 1
}
if $from_plan; then
    set_phase verify_media payload_invalid
    verify_payload || { printf 'Payload de instalação inválido.\n' >&2; exit 1; }
    check_capacity "$expected_size"
    set_phase storage storage_failed
    printf '%s\n' "$confirmation" | bash "$tools/storage-layout.sh" apply "$disk" "$expected_size" "$expected_sequence"
else
    bash "$tools/storage-layout.sh" apply "$disk" "$expected_size" "$expected_sequence"
fi

esp=$disk-part1
root_part=$disk-part2
root_uuid=$(blkid -s UUID -o value "$root_part")
esp_uuid=$(blkid -s UUID -o value "$esp")
temp=$(mktemp -d /run/prata-install.XXXXXX)
root=$temp/root
cleanup_pending=true
trap 'finish_install "$?"' EXIT
mkdir "$root"
set_phase deploy deploy_failed
mount -o subvol=@root "$root_part" "$root"
zstd -qdc -- "$payload/$stage4" |
    tar --extract --numeric-owner --acls --xattrs --xattrs-include='*' -f - -C "$root"
[[ -x $root/usr/lib/systemd/systemd && -x $root/usr/bin/startplasma-wayland ]]
set_phase configure configuration_failed
install -d "$root"/{boot,home,srv/{games,ai,render},var/cache,.snapshots,swap}
mount -o umask=0077 "$esp" "$root/boot"
mount -o subvol=@home "$root_part" "$root/home"
# A root-owned 0700 /home prevents the new account from accessing its home.
chmod 0755 "$root/home"
cat > "$root/etc/fstab" <<EOF
UUID=$root_uuid / btrfs defaults,subvol=@root 0 0
UUID=$esp_uuid /boot vfat umask=0077 0 2
UUID=$root_uuid /home btrfs defaults,subvol=@home 0 0
UUID=$root_uuid /srv/games btrfs defaults,subvol=@games 0 0
UUID=$root_uuid /srv/ai btrfs defaults,subvol=@ai 0 0
UUID=$root_uuid /srv/render btrfs defaults,subvol=@render 0 0
UUID=$root_uuid /var/cache btrfs defaults,subvol=@cache 0 0
UUID=$root_uuid /.snapshots btrfs defaults,subvol=@snapshots 0 0
UUID=$root_uuid /swap btrfs defaults,subvol=@swap 0 0
EOF
printf '%s\n' "$hostname" > "$root/etc/hostname"
chroot "$root" useradd --create-home --groups wheel --shell /bin/bash --comment "$full_name" -- "$user"
# Configure the installed user's Plasma layout, not the Live user's settings.
# Write as the new user inside the target, avoiding root-owned home files.
chroot --userspec="$user" "$root" /usr/bin/env -i \
    HOME="/home/$user" XDG_CONFIG_HOME="/home/$user/.config" PATH=/usr/bin:/bin /bin/bash -eu -c '
    umask 077
    mkdir -p "$HOME/.config"
    for pair in "Use=true" "LayoutList=$1" "VariantList=$2" "Model=$3" "SwitchMode=Global"; do
        kwriteconfig6 --file "$HOME/.config/kxkbrc" --group Layout --key "${pair%%=*}" "${pair#*=}"
    done
' bash "$xkb_layout" "$xkb_variant" "$xkb_model"
# XKB defaults for display manager and other graphical sessions.
install -d "$root/etc/X11/xorg.conf.d"
cat > "$root/etc/X11/xorg.conf.d/00-prata-keyboard.conf" <<EOF
Section "InputClass"
    Identifier "Prata keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "$xkb_layout"
    Option "XkbVariant" "$xkb_variant"
    Option "XkbModel" "$xkb_model"
EndSection
EOF
chmod 644 "$root/etc/X11/xorg.conf.d/00-prata-keyboard.conf"
printf '%s:%s\n' "$user" "$user_password" root "$root_password" | chroot "$root" chpasswd
unset user_password root_password

set_phase boot boot_failed
bootctl --esp-path="$root/boot" --no-variables install
bash "$tools/install-kernel.sh" "$payload/k0.tar.zst" --offline-root "$root"
if [[ $profile == virtual ]]; then
    bash "$tools/install-kernel.sh" "$payload/k1.tar.zst" --offline-root "$root"
    entry=prata-k1.conf
    # Keep a normal password-authenticated serial console on the virtual profile.
    systemctl --root="$root" enable serial-getty@ttyS0.service
else
    tar -xf "$payload/$nvidia" -C "$temp"
    bundle=$temp/nvidia-k2
    (cd "$bundle"; sha256sum --strict -c SHA256SUMS)
    bash "$bundle/profile/install-profile.sh" "$root"
    install -d "$root/run/prata-binpkgs"
    mount -t proc proc "$root/proc"
    mount -t sysfs -o ro sysfs "$root/sys"
    mount --rbind /dev "$root/dev"
    mount --make-rslave "$root/dev"
    mount --bind "$bundle/binpkgs" "$root/run/prata-binpkgs"
    unshare --net -- chroot "$root" env PKGDIR=/run/prata-binpkgs \
        emerge --usepkgonly --getbinpkg=n --binpkg-respect-use=y =x11-drivers/nvidia-drivers-595.112.07-r2
    bash "$tools/install-kernel.sh" "$bundle/k2-nvidia.tar.zst" --offline-root "$root"
    entry=prata-k2.conf
fi
# Hide the normal boot menu; hold Space at startup for recovery/diagnostics.
printf 'default %s\ntimeout 0\n' "$entry" > "$root/boot/loader/loader.conf"
set_phase finalize verification_failed
[[ -s $root/boot/EFI/BOOT/BOOTX64.EFI && -s $root/boot/loader/entries/$entry ]]
[[ -s $root/boot/loader/entries/prata-k0.conf && -d $root/home/$user ]]
[[ -f $root/etc/machine-id && ! -s $root/etc/machine-id ]]
sync
