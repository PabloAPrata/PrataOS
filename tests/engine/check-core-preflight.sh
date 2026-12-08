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
    blockdev:--getsize64) echo "${PRATA_QA_SIZE:-9663676416}" ;;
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
            case ${PRATA_QA_DEPLOY:-fail} in
                fail) exit 72 ;;
                interrupt) kill -TERM "$PPID" ;;
            esac
        fi ;;
    mountpoint:-q)
        if [[ -f $PRATA_QA/result ]]; then
            exec 8>>/run/prata-storage-layout.lock
            if flock -n 8; then echo 'lock released before cleanup' >&2; exit 71; fi
            echo 'lock held during cleanup' >> "$PRATA_QA/result"
        fi
        [[ ${PRATA_QA_DEPLOY:-fail} == success ]] ;;
    umount:-R) [[ ${PRATA_QA_CLEANUP:-success} == success ]] ;;
    chroot:*)
        case $2 in
            useradd) mkdir -p "$1/home/${@: -1}" ;;
            chpasswd) cat >/dev/null ;;
        esac ;;
    bootctl:--esp-path=*)
        esp=${1#*=}
        mkdir -p "$esp/EFI/BOOT" "$esp/loader/entries"
        printf 'boot\n' > "$esp/EFI/BOOT/BOOTX64.EFI" ;;
esac
MOCK
chmod +x "$work/bin/mock"
for tool in blockdev lsblk wipefs swapon blkid sgdisk mkfs.fat mkfs.btrfs udevadm
do ln -s mock "$work/bin/$tool"; done
for tool in btrfs chattr sync mount mountpoint umount chroot bootctl systemctl; do ln -s mock "$work/bin/$tool"; done
echo 37 > "$work/sequence"

payload=$PRATA_MEDIA/prata
stage=gentoo-prata-core-stage4.tar.zst
mkdir -p "$work/stage"/{usr/lib/systemd,usr/bin,etc} "$work/tools"
touch "$work/stage"/{usr/lib/systemd/systemd,usr/bin/startplasma-wayland,etc/machine-id}
chmod +x "$work/stage"/{usr/lib/systemd/systemd,usr/bin/startplasma-wayland}
tar -cf - -C "$work/stage" . | zstd -q -o "$payload/$stage"
printf 'fixture k0\n' > "$payload/k0.tar.zst"
printf 'fixture k1\n' > "$payload/k1.tar.zst"
printf 'fixture k2\n' > "$payload/nvidia-k2-595.112.07.tar"
(cd "$payload"; sha256sum "$stage" k0.tar.zst k1.tar.zst nvidia-k2-595.112.07.tar > SHA256SUMS)
cp "$payload/SHA256SUMS" "$work/clean-manifest"
cp "$project/installer/"{install-core,core-payload,storage-layout}.sh "$work/tools/"
cat > "$work/tools/install-kernel.sh" <<'KERNEL'
#!/usr/bin/env bash
set -eu
variant=${1##*/}
printf 'fixture kernel\n' > "$3/boot/loader/entries/prata-${variant%%.*}.conf"
KERNEL
installer=$work/tools/install-core.sh
trusted_hash=$(sha256sum "$work/clean-manifest")
trusted_hash=${trusted_hash%% *}

for profile in virtual physical; do
    expected=$(printf 'PRATA_PREFLIGHT_V1\t%s\t%s\nPRATA_DISK_V1\t9663676416\t37' "$profile" "$trusted_hash")
    [[ $(bash "$installer" --preflight "$path" "$profile" "$trusted_hash") == "$expected" ]]
done
[[ ! -f $work/writers && ! -e /run/prata-storage-layout.lock ]]

# Exercise Full before any writer can be invoked, using the same mock disk.
full=gentoo-prata-full-stage4.tar.zst
mv "$payload/$stage" "$payload/$full"
(cd "$payload"; sha256sum "$full" k0.tar.zst k1.tar.zst nvidia-k2-595.112.07.tar > SHA256SUMS)
full_hash=$(sha256sum "$payload/SHA256SUMS"); full_hash=${full_hash%% *}
if bash "$installer" --preflight "$path" virtual "$full_hash" full; then exit 1; fi
export PRATA_QA_SIZE=26843545600
expected=$(printf 'PRATA_PREFLIGHT_V1\tvirtual\t%s\nPRATA_DISK_V1\t26843545600\t37' "$full_hash")
[[ $(bash "$installer" --preflight "$path" virtual "$full_hash" full) == "$expected" ]]
# Core is the legacy default, and must refuse the Full filename even with its digest.
if bash "$installer" --preflight "$path" virtual "$full_hash"; then exit 1; fi
if bash "$installer" --preflight "$path" virtual "$trusted_hash" full; then exit 1; fi
unset PRATA_QA_SIZE
mv "$payload/$full" "$payload/$stage"
cp "$work/clean-manifest" "$payload/SHA256SUMS"
if bash "$installer" --preflight "$path" virtual "$trusted_hash" full; then exit 1; fi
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

rm -- "$work/result" "$work/writers"
mkdir -p /run/initramfs/live
/usr/bin/mount --bind "$PRATA_MEDIA" /run/initramfs/live
execute_plan() {
    bash "$installer" --execute-plan-v1 "$path" "$1" "$2" "$3" prata tester
}
confirmation='FORMATAR wwn-prata-fixture 9663676416'
records() {
    printf '%s\0' "$1" 'qa-senha-conta' 'qa-senha-root'
}
event() {
    printf 'PRATA_EXECUTOR_V1\t%s\t%s\t%s\n' "$1" "$2" "$3"
}
expect_events() {
    diff -u - "$work/plan.stdout"
    ! grep -Eq 'qa-senha-conta|qa-senha-root' "$work/plan.stderr"
}
reject_plan() {
    local last_phase=$1 error=$2 phase
    shift 2
    if execute_plan "$@" > "$work/plan.stdout" 2> "$work/plan.stderr"; then
        echo 'O executor aceitou um plano indevido.' >&2
        exit 1
    fi
    [[ ! -e $work/writers ]]
    {
        for phase in validate verify_media storage; do
            event phase "$phase" -
            if [[ $phase == "$last_phase" ]]; then break; fi
        done
        event error "$last_phase" "$error"
    } | expect_events
}

records "$confirmation" | reject_plan validate media_unavailable 9663676416 37 "$trusted_hash"
grep -Fq 'Entrada do plano inválida' "$work/plan.stderr"
/usr/bin/mount -o remount,bind,ro /run/initramfs/live

records 'SIMULAR wwn-prata-fixture 9663676416' | reject_plan validate invalid_plan 9663676416 37 "$trusted_hash"
printf '%s\0%s\0%s' "$confirmation" 'qa-senha-conta' 'qa-senha-root' |
    reject_plan validate invalid_plan 9663676416 37 "$trusted_hash"
{ records "$confirmation"; printf '\0'; } | reject_plan validate invalid_plan 9663676416 37 "$trusted_hash"
printf '%s\0%s\0%s\0' "$confirmation" $'senha\nroot:pesquisa' 'qa-senha-root' |
    reject_plan validate invalid_plan 9663676416 37 "$trusted_hash"
printf '%s\0%s\0%s\0' "$confirmation" 'qa-senha-conta' 'qa-senha-conta' |
    reject_plan validate invalid_plan 9663676416 37 "$trusted_hash"
records "$confirmation" | reject_plan validate invalid_plan 9663676416 0 "$trusted_hash"
records "$confirmation" | reject_plan verify_media payload_invalid 9663676416 37 "$(printf '%064d' 0)"
grep -Fq 'manifesto não corresponde' "$work/plan.stderr"
records 'FORMATAR wwn-prata-fixture 9663676417' | reject_plan storage storage_failed 9663676417 37 "$trusted_hash"
grep -Fq 'identidade do disco mudou' "$work/plan.stderr"
records "$confirmation" | reject_plan storage storage_failed 9663676416 36 "$trusted_hash"
grep -Fq 'identidade do disco mudou' "$work/plan.stderr"

(
    exec 8>>/run/prata-storage-layout.lock
    flock -n 8
    records "$confirmation" | reject_plan validate storage_busy 9663676416 37 "$trusted_hash"
    grep -Fq 'Outra operação de instalação' "$work/plan.stderr"
)

status=0
records "$confirmation" |
    PRATA_MEDIA=/invalid execute_plan 9663676416 37 "$trusted_hash" > "$work/plan.stdout" 2> "$work/plan.stderr" || status=$?
[[ $status == 72 ]]
deployment_events() {
    local phase
    for phase in validate verify_media storage deploy; do event phase "$phase" -; done
}
{ deployment_events; event error deploy deploy_failed; } | expect_events
[[ $(cat "$work/result") == $'lock held during deployment\nlock held during cleanup' ]]
[[ $(cat "$work/writers") == $'sgdisk\nmkfs.fat\nmkfs.btrfs' ]]
flock -n /run/prata-storage-layout.lock true
printf 'Entrada do plano, recusa de gravações indevidas e manutenção do lock validadas.\n'

status=0
records "$confirmation" |
    PRATA_QA_DEPLOY=interrupt execute_plan 9663676416 37 "$trusted_hash" > "$work/plan.stdout" 2> "$work/plan.stderr" || status=$?
[[ $status == 143 ]]
{ deployment_events; event error deploy interrupted; } | expect_events
flock -n /run/prata-storage-layout.lock true

all_events() {
    local phase
    deployment_events
    for phase in configure boot finalize; do event phase "$phase" -; done
}
records "$confirmation" |
    PRATA_QA_DEPLOY=success execute_plan 9663676416 37 "$trusted_hash" > "$work/plan.stdout" 2> "$work/plan.stderr"
{ all_events; event done finalize -; } | expect_events
grep -Fq 'Instalação offline concluída' "$work/plan.stderr"
[[ -z $(find /run -maxdepth 1 -name 'prata-install.*' -print) ]]

status=0
records "$confirmation" |
    PRATA_QA_DEPLOY=success PRATA_QA_CLEANUP=fail execute_plan 9663676416 37 "$trusted_hash" > "$work/plan.stdout" 2> "$work/plan.stderr" || status=$?
[[ $status == 1 ]]
{ all_events; event error finalize cleanup_failed; } | expect_events
! grep -Fq 'Instalação offline concluída' "$work/plan.stderr"
flock -n /run/prata-storage-layout.lock true
printf 'Eventos de fase, conclusão, falha e interrupção validados no stdout.\n'

printf '%s\n' senha-teste senha-teste root-teste root-teste "$confirmation" |
    PRATA_QA_DEPLOY=success bash "$installer" "$path" virtual prata tester > "$work/interactive.stdout" 2> "$work/interactive.stderr"
grep -Fq 'Instalação offline concluída' "$work/interactive.stdout"
! grep -Fq 'PRATA_EXECUTOR_V1' "$work/interactive.stdout"
TEST
