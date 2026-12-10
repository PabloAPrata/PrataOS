#!/usr/bin/env bash
set -euo pipefail
umask 077
here=$(cd -- "$(dirname -- "$0")" && pwd)
project=$(realpath -- "$here/../..")
out=$(realpath -m -- "${1:?Informe diretório de teste novo}")
code=$(realpath -e -- "${OVMF_CODE:?Informe OVMF_CODE Secure Boot/SMM raw}")
vars=$(realpath -e -- "${OVMF_VARS:?Informe OVMF_VARS vazio raw}")
mkdir -- "$out"
keys=$(mktemp -d)
trap 'rm -rf -- "$keys"' EXIT
for cert in platform trusted foreign revoked; do
    openssl req -new -x509 -newkey rsa:2048 -nodes -sha256 -days 1 \
        -subj "/CN=PrataOS QA $cert/" -keyout "$keys/$cert.key" -out "$keys/$cert.pem" \
        2> "$out/openssl.log"
    openssl x509 -in "$keys/$cert.pem" -outform DER -out "$keys/$cert.der"
done
python3 "$here/ovmf-vars.py" "$vars" "$out/enrolled.fd" "$keys/"{platform,trusted,revoked}.der
if [[ -n ${OVMF_TEST_PROBE:-} ]]; then
    cp -- "$OVMF_TEST_PROBE" "$out/unsigned.efi"
else
# The EFI application writes a deterministic token to QEMU's debugcon and exits.
cat > "$out/probe.c" <<'C'
__attribute__((ms_abi)) unsigned long efi_main(void *image, void *system)
{
    static const char marker[] = "PRATA_EFI_EXECUTED\n";
    for (unsigned i = 0; i < sizeof(marker) - 1; i++)
        __asm__ volatile ("outb %0, %1" : : "a"(marker[i]), "Nd"((unsigned short)0xe9));
    __asm__ volatile ("outb %0, %1" : : "a"((unsigned char)0x10), "Nd"((unsigned short)0xf4));
    return 0;
}
C
gcc -c -ffreestanding -fno-stack-protector -fpie -mno-red-zone -o "$out/probe.o" "$out/probe.c"
cat > "$out/probe.ld" <<'LINKER'
ENTRY(efi_main)
SECTIONS {
    . = 0x101000;
    .text : { *(.text*) *(.rodata*) }
    . = ALIGN(0x1000);
    .reloc : { LONG(0x1000) LONG(12) SHORT(0) SHORT(0) }
    /DISCARD/ : { *(.eh_frame*) *(.comment) *(.note*) }
}
LINKER
ld -T "$out/probe.ld" -o "$out/probe.elf" "$out/probe.o"
objcopy -O pei-x86-64 --subsystem efi-app --image-base 0x100000 \
    "$out/probe.elf" "$out/unsigned.efi"
fi
for cert in trusted foreign revoked; do
    if command -v sbsign >/dev/null; then
        sbsign --cert "$keys/$cert.pem" --key "$keys/$cert.key" --output "$out/$cert.efi" "$out/unsigned.efi"
    else
        /usr/lib/systemd/systemd-sbsign sign --certificate="$keys/$cert.pem" \
            --private-key="$keys/$cert.key" --output="$out/$cert.efi" "$out/unsigned.efi"
    fi
done
python3 - "$out/trusted.efi" "$out/tampered.efi" <<'PY'
from pathlib import Path
import sys
image = Path(sys.argv[1]).read_bytes()
marker = b"PRATA_EFI_EXECUTED"
assert image.count(marker) == 1
Path(sys.argv[2]).write_bytes(image.replace(marker, b"PRATA_EFI_MODIFIED", 1))
PY

boot() {
    local name=$1 store=$2 expect=$3 image=${4:-$1}
    local status=0
    truncate -s 64M "$out/$name.fat"
    mkfs.vfat -F32 "$out/$name.fat" > /dev/null
    mmd -i "$out/$name.fat" ::/EFI ::/EFI/BOOT
    mcopy -i "$out/$name.fat" "$out/$image.efi" ::/EFI/BOOT/BOOTX64.EFI
    cp -- "$store" "$out/$name.fd"
    timeout 30 qemu-system-x86_64 -machine q35,smm=on,accel=tcg \
        -global driver=cfi.pflash01,property=secure,value=on -m 256 -nic none \
        -drive "if=pflash,format=raw,readonly=on,file=$code" \
        -drive "if=pflash,format=raw,file=$out/$name.fd" \
        -drive "format=raw,file=$out/$name.fat" \
        -device isa-debug-exit,iobase=0xf4,iosize=4 \
        -debugcon "file:$out/$name.debug" -serial "file:$out/$name.serial" \
        -display none -no-reboot > "$out/$name.qemu" 2>&1 || status=$?
    if [[ $expect == yes ]]; then
        [[ $status == 33 ]]
        grep -Fxq PRATA_EFI_EXECUTED "$out/$name.debug"
    else
        [[ $status == 124 ]]
        grep -Eiq 'security violation|access denied' "$out/$name.serial"
        ! grep -Eq 'PRATA_EFI_(EXECUTED|MODIFIED)' "$out/$name.debug"
    fi
    printf '%s: %s\n' "$name" "$expect"
}
boot setup-mode "$vars" yes unsigned
boot trusted "$out/enrolled.fd" yes
for negative in unsigned foreign revoked tampered; do
    boot "$negative" "$out/enrolled.fd" no
done

# Exercise the same optical and hybrid USB layout used by Live and Recovery.
mkdir "$out/tree"
bash "$project/build/pack-secure-iso.sh" "$out/tree" PRATA_QA "$out/trusted.efi" "$out/fixture.iso"
for transport in optical usb; do
    cp -- "$out/enrolled.fd" "$out/$transport.fd"
    if [[ $transport == optical ]]; then
        media=(-cdrom "$out/fixture.iso")
    else
        media=(-device qemu-xhci -drive "if=none,id=iso,format=raw,readonly=on,file=$out/fixture.iso"
            -device usb-storage,drive=iso)
    fi
    status=0
    timeout 30 qemu-system-x86_64 -machine q35,smm=on,accel=tcg \
        -global driver=cfi.pflash01,property=secure,value=on -m 256 -nic none \
        -drive "if=pflash,format=raw,readonly=on,file=$code" \
        -drive "if=pflash,format=raw,file=$out/$transport.fd" "${media[@]}" \
        -device isa-debug-exit,iobase=0xf4,iosize=4 \
        -debugcon "file:$out/$transport.debug" -serial "file:$out/$transport.serial" \
        -display none -no-reboot > "$out/$transport.qemu" 2>&1 || status=$?
    [[ $status == 33 ]]
    grep -Fxq PRATA_EFI_EXECUTED "$out/$transport.debug"
    printf '%s: yes\n' "$transport"
done
