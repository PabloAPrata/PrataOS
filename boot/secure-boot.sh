#!/usr/bin/env bash
# Shared by the build host and the installed system.
die() { printf '%s\n' "$*" >&2; exit 1; }

private_key() {
    local key directory metadata
    key=$(realpath -e -- "$1") || die "Chave de assinatura indisponível."
    [[ -f $key && $key != "$2" && $key != "$2/"* ]] || die "Chave dentro da árvore de saída."
    metadata=$(stat -c '%u:%a' -- "$key")
    [[ $metadata == 0:600 || $metadata == 0:400 ]] || die "A chave precisa pertencer a root e ter modo 0400 ou 0600."
    directory=$(dirname -- "$key")
    [[ $(stat -c '%u:%a' -- "$directory") == 0:700 ]] || die "Use um diretório de chaves root:0700."
    printf '%s\n' "$key"
}

verify_efi() {
    sbverify --cert "$1" "$2"
}

sign_efi() (
    local cert=$1 key=$2 input=$3 output=$4
    local staged
    staged=$(mktemp "${output%/*}/.prata-efi.XXXXXXXX")
    trap 'rm -f -- "$staged"' EXIT
    sbsign --cert "$cert" --key "$key" --output "$staged" "$input" || return
    verify_efi "$cert" "$staged" || return
    chmod 0644 "$staged"
    mv -fT -- "$staged" "$output"
)

build_uki() {
    local stub=$1 kernel=$2 initrd=$3 release=$4 cmdline=$5 output=$6
    local -a os_release_args=()
    if [[ -n ${7:-} ]]; then os_release_args=(--os-release="@$7"); fi
    ukify build --config=/dev/null --stub="$stub" --linux="$kernel" --initrd="$initrd" "${os_release_args[@]}" \
        --uname="$release" --cmdline="$cmdline" --output="$output"
}

installed_cmdline() {
    local args='root=gpt-auto rootfstype=btrfs rootflags=subvol=@ rw module.sig_enforce=1 lockdown=integrity'
    case "$1" in
        k0) printf '%s\n' "$args loglevel=5" ;;
        k3) printf '%s\n' "$args quiet splash" ;;
        *) die "Variante de UKI desconhecida." ;;
    esac
}
