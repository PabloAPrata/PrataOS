#!/usr/bin/env bash
set -euo pipefail
mode=${1:?Use bios, uefi ou uefi-secure}
iso=$(realpath -e -- "${2:?Informe a ISO}")
scratch=$(realpath -m -- "${3:?Informe um diretório novo para a VM}")
[[ -f $iso ]]
case "$mode" in
    bios) ;;
    uefi|uefi-secure)
        code=$(realpath -e -- "${OVMF_CODE:?Informe OVMF_CODE}")
        vars=$(realpath -e -- "${OVMF_VARS:?Informe OVMF_VARS}")
        [[ -f $code && -f $vars ]]
        ;;
    *) exit 2 ;;
esac
command -v qemu-system-x86_64 >/dev/null
command -v qemu-img >/dev/null
mkdir -- "$scratch"
flags=()
if [[ $mode == uefi* ]]; then
    cp -- "$vars" "$scratch/vars.fd"
    flags=(-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=$scratch/vars.fd")
fi
machine=q35,accel=kvm:tcg
if [[ $mode == uefi-secure ]]; then
    machine+=,smm=on
    flags+=(-global driver=cfi.pflash01,property=secure,value=on)
fi
if [[ -n ${SWTPM_SOCKET:-} ]]; then
    [[ -S $SWTPM_SOCKET ]]
    flags+=(-chardev "socket,id=chrtpm,path=$SWTPM_SOCKET" -tpmdev emulator,id=tpm0,chardev=chrtpm
        -device tpm-tis,tpmdev=tpm0)
fi
qemu-img create -f qcow2 "$scratch/prata.qcow2" 50G
# Only the new VM disk and firmware vars are writable. No network or host disks.
exec qemu-system-x86_64 -machine "$machine" -cpu max -smp 4 -m 6144 -nic none \
    -boot menu=on,order=d "${flags[@]}" -cdrom "$iso" -serial "file:$scratch/serial.log" \
    -drive "if=none,id=prata,format=qcow2,file=$scratch/prata.qcow2" \
    -device virtio-blk-pci,drive=prata,serial=PRATA_QA
