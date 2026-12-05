#!/usr/bin/env bash
set -euo pipefail

[[ $EUID == 0 ]] || { echo 'Execute como root na VM de testes.' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

# Mounts and the lock file are private to this test. Writer commands are stubs.
unshare --mount --propagation private bash -s -- "$root" "$work" <<'TEST'
set -euo pipefail
project=$1
work=$2
export PRATA_QA=$work PRATA_MEDIA=$work/media
export PATH=$work/bin:$PATH
mkdir -p "$work"/{bin,dev/disk/by-id,sys/firmware/efi,run,media/prata}
touch "$work/dev/null" "$work/dev/qa"
mount --bind /dev/null "$work/dev/null"
mount --bind "$work/dev" /dev
mount --bind "$work/sys" /sys
mount --bind "$work/run" /run
ln -s ../../qa /dev/disk/by-id/wwn-prata-fixture
path=/dev/disk/by-id/wwn-prata-fixture

cat > "$work/bin/mock" <<'MOCK'
#!/usr/bin/env bash
set -eu
case ${0##*/}:${1-} in
    blockdev:--getsize64) echo 9663676416 ;;
    blockdev:--getdiskseq)
        if [[ ${PRATA_QA_REPLACE_AFTER_CONFIRMATION:-0} == 1 ]]; then
            count=$(cat "$PRATA_QA/sequence-reads")
            printf '%s\n' "$((count + 1))" > "$PRATA_QA/sequence-reads"
            if (( count >= 2 )); then echo 38; exit 0; fi
        fi
        cat "$PRATA_QA/sequence" ;;
    blockdev:--getro) printf '%s\n' "${PRATA_QA_READ_ONLY:-0}" ;;
    blockdev:--rereadpt) ;;
    lsblk:-dnro)
        case $2 in
            TYPE) echo disk ;;
            PKNAME) echo qa ;;
            MOUNTPOINTS) ;;
        esac ;;
    lsblk:-nr) echo disk ;;
    wipefs:--no-act) ;;
    swapon:--show=NAME) ;;
    blkid:*) echo 11111111-1111-1111-1111-111111111111 ;;
    sgdisk:*|mkfs.fat:*|mkfs.btrfs:*) echo "${0##*/}" >> "$PRATA_QA/writers" ;;
    mount:-o)
        if [[ $2 == subvol=@root ]]; then
            exec 8>>/run/prata-storage-layout.lock
            if flock -n 8; then echo 'lock released before deployment' >&2; exit 71; fi
            echo 'lock held during deployment' >> "$PRATA_QA/result"
            exit 72
        fi ;;
    mountpoint:-q)
        if [[ -f $PRATA_QA/result ]]; then
            exec 8>>/run/prata-storage-layout.lock
            if flock -n 8; then echo 'lock released before cleanup' >&2; exit 71; fi
            echo 'lock held during cleanup' >> "$PRATA_QA/result"
        fi
        exit 1 ;;
esac
MOCK
chmod +x "$work/bin/mock"
for tool in blockdev lsblk wipefs swapon blkid sgdisk mkfs.fat mkfs.btrfs udevadm
do ln -s mock "$work/bin/$tool"; done
for tool in btrfs chattr sync mount mountpoint; do ln -s mock "$work/bin/$tool"; done
echo 37 > "$work/sequence"

payload=$PRATA_MEDIA/prata
stage=gentoo-prata-core-stage4.tar.zst
printf 'fixture stage4\n' | zstd -q -o "$payload/$stage"
printf 'fixture k0\n' > "$payload/k0.tar.zst"
printf 'fixture k1\n' > "$payload/k1.tar.zst"
printf 'fixture k2\n' > "$payload/nvidia-k2-595.112.07.tar"
(cd "$payload"; sha256sum "$stage" k0.tar.zst k1.tar.zst nvidia-k2-595.112.07.tar > SHA256SUMS)
cp "$payload/SHA256SUMS" "$work/clean-manifest"
installer=$project/installer/install-core.sh
trusted_hash=$(sha256sum "$work/clean-manifest")
trusted_hash=${trusted_hash%% *}

for profile in virtual physical; do
    expected=$(printf 'PRATA_PREFLIGHT_V1\t%s\t%s\nPRATA_DISK_V1\t9663676416\t37' "$profile" "$trusted_hash")
    [[ $(bash "$installer" --preflight "$path" "$profile" "$trusted_hash") == "$expected" ]]
done
[[ ! -f $work/writers && ! -e /run/prata-storage-layout.lock ]]

printf 'outro k0\n' > "$payload/k0.tar.zst"
(cd "$payload"; sha256sum "$stage" k0.tar.zst k1.tar.zst nvidia-k2-595.112.07.tar > SHA256SUMS)
if bash "$installer" --preflight "$path" virtual "$trusted_hash" > "$work/rejected" 2>&1; then
    echo 'Uma mídia com manifesto substituído foi aceita.' >&2
    exit 1
fi
grep -Fq 'manifesto não corresponde' "$work/rejected"
printf 'fixture k0\n' > "$payload/k0.tar.zst"
cp "$work/clean-manifest" "$payload/SHA256SUMS"

reject_preflight() {
    if bash "$installer" --preflight "$path" virtual > "$work/rejected" 2>&1; then
        echo 'A pré-verificação deveria falhar.' >&2
        exit 1
    fi
    [[ ! -f $work/writers && ! -e /run/prata-storage-layout.lock ]]
}
export PRATA_QA_READ_ONLY=1
reject_preflight
unset PRATA_QA_READ_ONLY
printf 'alterado\n' >> "$payload/k0.tar.zst"
reject_preflight
printf 'fixture k0\n' > "$payload/k0.tar.zst"
printf '%064d  ../outside\n' 0 >> "$payload/SHA256SUMS"
reject_preflight
cp "$work/clean-manifest" "$payload/SHA256SUMS"
mv "$payload/k0.tar.zst" "$work/k0"
ln -s "$work/k0" "$payload/k0.tar.zst"
reject_preflight
mv -fT "$work/k0" "$payload/k0.tar.zst"

layout=$project/installer/storage-layout.sh
if rejected=$(bash "$layout" apply "$path" 9663676416 37 </dev/null 2>&1); then
    echo 'O caminho interno aceitou aplicar sem o bloqueio pai.' >&2
    exit 1
fi
[[ $rejected == *'Descritor do bloqueio'* ]]
[[ ! -f $work/writers ]]

(
    exec 9>>/run/prata-storage-layout.lock
    flock -n 9
    if bash "$layout" apply "$path" 9663676416 36 </dev/null; then exit 1; fi
)
[[ ! -f $work/writers ]]

echo 0 > "$work/sequence-reads"
if rejected=$(printf '%s\n' 'FORMATAR wwn-prata-fixture 9663676416' |
    PRATA_QA_REPLACE_AFTER_CONFIRMATION=1 bash "$layout" apply "$path" 2>&1); then
    echo 'A troca do disco deveria impedir a gravação.' >&2
    exit 1
fi
[[ $rejected == *'A sequência de /dev/qa mudou.'* && ! -f $work/writers ]]

if printf '%s\n' senha-teste senha-teste root-teste root-teste ERRADO |
    bash "$installer" "$path" virtual prata tester; then exit 1; fi
[[ ! -f $work/writers ]]

status=0
printf '%s\n' senha-teste senha-teste root-teste root-teste 'FORMATAR wwn-prata-fixture 9663676416' |
    bash "$installer" "$path" virtual prata tester || status=$?
[[ $status == 72 ]]
[[ $(cat "$work/result") == $'lock held during deployment\nlock held during cleanup' ]]
[[ $(cat "$work/writers") == $'sgdisk\nmkfs.fat\nmkfs.btrfs' ]]
flock -n /run/prata-storage-layout.lock true
printf 'Pré-verificação, confirmação e bloqueio da Core validados em namespace isolado.\n'
TEST
