#!/usr/bin/env bash
# Invoked in a private mount namespace: compare a reflinked prior Live with an
# authenticated, read-only ISO and an ephemeral overlay of its installer edits.
set -Eeuo pipefail
: "${run:?Informe o RUN privado de retomada}"
[[ $# == 3 ]]
source build/repack-installer-source.sh
iso=$1
hash=$2
root=$3
[[ $root == "$run/roots/live" && -d $root &&
    $hash =~ ^[a-f0-9]{64}$ ]] || exit 2
work=$(mktemp -d "$run/roots/.ref-live.XXXXXXXX")
iso_mount=$work/iso
lower=$work/lower
ref=$work/ref
mounts=()
cleanup() {
    local status=$? index
    trap - EXIT
    for ((index=${#mounts[@]}-1; index>=0; index--)); do
        if ! umount -- "${mounts[index]}"; then
            printf 'Falha ao desmontar a referência de retomada. Área preservada: %s\n' "$work" >&2
            exit 1
        fi
    done
    rm -rf --one-file-system -- "$work" || exit 1
    exit "$status"
}
trap cleanup EXIT
phase='montagem isolada'
trap 'printf "RETOMADA_LIVE_FALHA fase=%s linha=%s status=%s\n" "$phase" "$LINENO" "$?" >&2' ERR
mkdir -- "$iso_mount" "$lower" "$ref" "$work/upper" "$work/overlay-work"
mount -t iso9660 -o ro,loop,nodev,nosuid,noexec -- "$iso" "$iso_mount"
mounts+=("$iso_mount")

phase='verificação dm-verity da referência'
data=$iso_mount/LiveOS/squashfs.img
tree=$iso_mount/LiveOS/squashfs.verity
[[ -f $data && -f $tree && ! -L $data && ! -L $tree ]]
veritysetup verify "$data" "$tree" "$hash"
mount -t squashfs -o ro,loop,nodev,nosuid,noexec -- "$data" "$lower"
mounts+=("$lower")

phase='configuração em overlay da referência'
mount -t overlay overlay -o "lowerdir=$lower,upperdir=$work/upper,workdir=$work/overlay-work" "$ref"
mounts+=("$ref")
bash build/apply-live-installer.sh "$ref"

phase='comparação de conteúdo e metadados'
prata_compare_live_trees "$ref" "$root" "$run/logs/live-root-diff.txt"
