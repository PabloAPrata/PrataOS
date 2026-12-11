#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/candidate-common.sh"
check_destination
mode=${1:?Use prepare, live, recovery, install, install-dual, check-dual, k3, k0, revoked, tampered, capture, record-console ou report}
shift
ovmf=$(realpath -e -- "${OVMF_CODE:-/usr/share/edk2/OvmfX64/OVMF_CODE.secboot.fd}")
project=$(realpath -e -- "$ops/../..")
if [[ $mode == prepare ]]; then
    [[ ( $# -ge 1 && $# -le 3 ) && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] || fail 'Uso: candidate-vm-qa.sh prepare RUN [TOOLS_ROOT] [CANDIDATE]'
    id=$1
    sbverify=$(qa_sbverify "${2:-}")
    for tool in qemu-system-x86_64 qemu-img xorriso mcopy veritysetup objcopy python3 unsquashfs; do
        command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
    done
    [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]] || fail 'KVM indisponível.'
    prep=$(bash "$ops/prepare-candidate-qa.sh" "$id" "${3:-}")
    printf '%s\n' "$prep"
    qa=$(sed -n 's/^QA_ROOT=//p' <<< "$prep")
    candidate=$(cat "$qa/candidate")
    run=$destination/runs/$id
    cert=$run/inputs/sb-efi.pem
    cmp "$cert" "$candidate/secure-boot-db.pem"
    helper=$qa/helper
    mkdir "$helper" "$qa/extract"
    cp "$ops/qa-guest.sh" "$qa/run" "$cert" "$helper/"
    mv "$helper/sb-efi.pem" "$helper/secure-boot-db.pem"
    cp "$run/kernel/"{k0,k3}.release "$helper/"
    for edition in live recovery; do
        work=$qa/extract/$edition
        mkdir "$work"
        iso=$candidate/prata-personal-$edition.iso
        xorriso -osirrox on -indev "$iso" -extract /boot/efi.img "$work/esp.img" \
            -extract /LiveOS/squashfs.img "$work/data" -extract /LiveOS/squashfs.verity "$work/tree"
        mcopy -i "$work/esp.img" ::/EFI/BOOT/BOOTX64.EFI "$work/BOOTX64.EFI"
        "$sbverify" --cert "$cert" "$work/BOOTX64.EFI"
        objcopy --dump-section ".cmdline=$work/cmdline" "$work/BOOTX64.EFI" "$work/objcopy.efi"
        hash=$(tr '\000' '\n' < "$work/cmdline" | tr ' ' '\n' | sed -n 's/^prata\.verity=//p')
        [[ $hash =~ ^[0-9a-f]{64}$ ]]
        printf '%s\n' "$hash" > "$helper/$edition.root-hash"
        veritysetup verify "$work/data" "$work/tree" "$hash"
        # Corrupt one byte in a disposable extraction, then require a verity mismatch.
        python3 - "$work/data" <<'PY'
import sys
with open(sys.argv[1], "r+b") as image:
    first = image.read(1)
    if not first:
        raise SystemExit("empty dm-verity fixture")
    image.seek(0)
    image.write(bytes([first[0] ^ 1]))
PY
        if LC_ALL=C veritysetup verify "$work/data" "$work/tree" "$hash" > "$qa/$edition-verity-negative.log" 2>&1; then
            fail "dm-verity aceitou $edition adulterado."
        fi
        grep -Eiq 'verification failed|verification of data area failed' "$qa/$edition-verity-negative.log"
        rm -- "$work/data" "$work/tree" "$work/objcopy.efi"
    done
    # Create valid FAT media that differs only in signed .osrel content.
    work=$qa/extract/live
    python3 - "$work/BOOTX64.EFI" "$qa/tampered.efi" <<'PY'
from pathlib import Path
import struct
import sys

data = bytearray(Path(sys.argv[1]).read_bytes())
pe, = struct.unpack_from("<I", data, 60)
if data[pe:pe + 4] != b"PE\0\0":
    raise SystemExit("UKI does not have a PE header")
count, = struct.unpack_from("<H", data, pe + 6)
optional, = struct.unpack_from("<H", data, pe + 20)
for index in range(count):
    section = pe + 24 + optional + 40 * index
    if data[section:section + 8].rstrip(b"\0") == b".osrel":
        size, start = struct.unpack_from("<II", data, section + 16)
        if not (0 < size <= len(data) - start and start > section):
            raise SystemExit("invalid .osrel range")
        data[start] ^= 1
        Path(sys.argv[2]).write_bytes(data)
        break
else:
    raise SystemExit("UKI is missing .osrel")
PY
    if "$sbverify" --cert "$cert" "$qa/tampered.efi" > "$qa/tampered-sbverify.log" 2>&1; then
        fail 'sbverify aceitou a UKI adulterada.'
    fi
    grep -Eiq 'Hash.*mismatch|Signature verification failed' "$qa/tampered-sbverify.log"
    cp "$work/esp.img" "$qa/tampered.fat"
    mcopy -o -i "$qa/tampered.fat" "$qa/tampered.efi" ::/EFI/BOOT/BOOTX64.EFI
    for directory in EFI/BOOT EFI/PrataOS; do mkdir -p "$qa/esp/$directory"; done
    for pair in refind:EFI/BOOT/BOOTX64.EFI k0:EFI/PrataOS/k0.efi k3:EFI/PrataOS/k3.efi; do
        file=${pair#*:}
        unsquashfs -cat "$candidate/target.squashfs" "usr/share/prata/secure-boot/${pair%:*}.efi" > "$qa/esp/$file"
        "$sbverify" --cert "$cert" "$qa/esp/$file"
    done
    (cd "$qa/esp"; sha256sum EFI/BOOT/BOOTX64.EFI EFI/PrataOS/{k0,k3}.efi) > "$helper/installed.sha256"
    xorriso -as mkisofs -quiet -V PRATA_QA_HELPER -R -o "$qa/helper.iso" "$helper"
    sha256sum -- "$qa/"{helper.iso,tampered.fat,trusted-vars.fd,revoked-vars.fd} >> "$qa/inputs.sha256"
    printf '%s\n' "$ovmf" > "$qa/ovmf-code"
    touch "$qa/prepared.ok"
    printf 'QA_PREPARADO=OK QA_ROOT=%s\n' "$qa"
    exit
fi

qa=$(realpath -e -- "${1:?Informe QA_ROOT}")
shift
[[ $qa == "$destination"/secure-boot-qa.* && ${qa#"$destination/"} != */* &&
    $(stat -c '%u:%a' "$qa") == 0:700 && -f $qa/prepared.ok ]] || fail 'QA_ROOT inválido.'
id=$(cat "$qa/run")
[[ $id =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]]
if [[ $mode == check-dual ]]; then
    [[ $# == 1 && ( $1 == unchanged || $1 == installed ) ]]
    exec 9>"$qa/vm.lock"
    flock -xn 9 || fail 'Encerre a VM antes de verificar o disco.'
    python3 "$ops/qa-dual-disk.py" "$1" "$qa/install-dual" | tee "$qa/install-dual/$1.log"
    exit
fi
if [[ $mode == report ]]; then
    for case in live recovery install k3 k0 revoked tampered; do
        if [[ $case == live || $case == install ]]; then
            log=$qa/$case/console.txt
            expected="PRATA QA OK ${case^^}"
            [[ -s $qa/$case/evidence.ppm && -s $log ]] || fail "Falta captura/OCR do console: $case"
            if [[ $case == install ]]; then
                [[ -s $qa/install/calamares.ppm ]] || fail 'Falta captura da conclusão do Calamares.'
            fi
            grep -Fxi "$expected" "$log" || fail "Resultado do console pendente: $case"
            if [[ -s $qa/$case/console-review.sha256 ]]; then
                sha256sum --strict -c "$qa/$case/console-review.sha256"
                printf '%s: captura conferida pelo operador\n' "$case"
            fi
            continue
        fi
        if [[ $case == revoked || $case == tampered ]]; then
            expected="PRATA_QA_REJEITADO $id $case"
            log=$qa/$case/result
        else
            expected="PRATA_QA_OK $id $case"
            log=$qa/$case/serial.log
        fi
        if [[ -s $log ]] && tr -d '\r' < "$log" | grep -Fx "$expected"; then
            if [[ $case == k0 || $case == k3 ]]; then
                [[ -s $qa/$case/refind.ppm ]] || fail "Falta captura do menu rEFInd para $case."
            fi
        else
            fail "Evidência pendente: $case"
        fi
    done
    if [[ -f $qa/candidate && $(cat "$qa/candidate") != "$destination/candidates/$id" ]]; then
        for proof in unchanged installed; do
            grep -Fx "GPT_DUAL_QA=OK $proof" "$qa/install-dual/$proof.log" ||
                fail "Evidência de armazenamento dual boot pendente: $proof"
        done
    fi
    printf 'QA_VM_EVIDENCIAS=OK QA_ROOT=%s\n' "$qa"
    exit
fi
if [[ $mode == record-console ]]; then
    [[ $# == 1 && ( $1 == live || $1 == install ) && -t 0 ]]
    case_dir=$qa/$1
    [[ -s $case_dir/evidence.ppm ]] || fail 'Capture primeiro a tela do terminal da VM.'
    expected="PRATA QA OK ${1^^}"
    printf 'Confira o marcador na captura %s. Digite a linha exibida: ' "$case_dir/evidence.ppm"
    IFS= read -r observed
    [[ $observed == "$expected" ]] || fail 'A captura ainda não foi aprovada.'
    sha256sum -- "$case_dir/evidence.ppm" > "$case_dir/console-review.sha256"
    printf '%s\n' "$observed" > "$case_dir/console.txt"
    exit
fi
if [[ $mode == capture ]]; then
    [[ $# == 1 && ( $1 == k3 || $1 == k0 || $1 == live || $1 == install || $1 == calamares ) ]]
    if [[ $1 == calamares ]]; then
        case_dir=$qa/install
    else
        case_dir=$qa/$1
    fi
    screenshot=$case_dir/refind.ppm
    if [[ $1 == live || $1 == install ]]; then
        screenshot=$case_dir/evidence.ppm
    elif [[ $1 == calamares ]]; then
        screenshot=$case_dir/calamares.ppm
    fi
    python3 - "$case_dir" "$screenshot" <<'PY'
from pathlib import Path
import json
import socket
import sys

case = Path(sys.argv[1])
image = Path(sys.argv[2])
with socket.socket(socket.AF_UNIX) as qmp:
    qmp.settimeout(5)
    qmp.connect(str(case / "qmp.sock"))
    with qmp.makefile("rwb") as stream:
        greeting = json.loads(stream.readline())
        if "QMP" not in greeting:
            raise SystemExit("missing QMP greeting")
        for command in (
            {"execute": "qmp_capabilities"},
            {"execute": "screendump", "arguments": {"filename": str(image)}},
        ):
            stream.write(json.dumps(command).encode() + b"\n")
            stream.flush()
            while True:
                response = json.loads(stream.readline())
                if "error" in response:
                    raise SystemExit(str(response["error"]))
                if "return" in response:
                    break
PY
    if [[ $1 == live || $1 == install ]]; then
        rm -f -- "$case_dir/console.txt" "$case_dir/console-review.sha256"
        if command -v tesseract >/dev/null &&
            tesseract "$screenshot" "$case_dir/console" -l eng --psm 11 &&
            grep -Fxi "PRATA QA OK ${1^^}" "$case_dir/console.txt"; then
            printf 'Marcador reconhecido por OCR.\n'
        else
            rm -f -- "$case_dir/console.txt"
            printf 'Captura salva em %s. Confira-a com record-console.\n' "$screenshot"
        fi
    fi
    exit
fi
[[ $# == 1 ]] || fail 'Informe o diretório local para o console VNC.'
viewer=$(realpath -e -- "$1")
[[ ${SUDO_UID:-} =~ ^[1-9][0-9]*$ && $viewer == /run/user/"$SUDO_UID"/prata-qa.* &&
    ${viewer#/run/user/"$SUDO_UID"/} != */* && $(stat -c '%u:%a' "$viewer") == "$SUDO_UID:700" ]] ||
    fail 'Use mktemp -d no /run/user do operador e execute via sudo.'
sock=$viewer/$mode.sock
[[ ! -e $sock && ! -L $sock ]]

ovmf=$(cat "$qa/ovmf-code")
sha256sum --strict --quiet -c "$qa/inputs.sha256"
candidate=$destination/candidates/$id
if [[ -f $qa/candidate ]]; then
    configured_candidate=$(cat "$qa/candidate")
    if [[ $configured_candidate != "$candidate" ]]; then
        candidate=$(qa_candidate "$id" "$configured_candidate")
    fi
fi
case_dir=$qa/$mode
template=trusted
media=()
disk=()
case "$mode" in
    live|recovery|install|install-dual|revoked)
        edition=$mode
        [[ $mode == recovery ]] || edition=live
        iso=$candidate/prata-personal-$edition.iso
        (cd "$candidate"
            awk -v name="./prata-personal-$edition.iso" '$2==name {print; ++n} END{exit n!=1}' SHA256SUMS |
                sha256sum --strict -c -)
        media=(-drive "if=none,id=livecd,media=cdrom,format=raw,readonly=on,file=$iso"
            -device ide-cd,bus=qa-ahci.0,drive=livecd,bootindex=1)
        [[ $mode != revoked ]] || template=revoked
        ;;
    tampered)
        media=(-drive "if=none,id=negative,format=raw,readonly=on,file=$qa/tampered.fat"
            -device virtio-blk-pci,drive=negative,bootindex=1)
        ;;
    k0|k3)
        disk_log=$qa/install/console.txt
        [[ -f $qa/install/prata.qcow2 && -s $qa/install/calamares.ppm && -s $disk_log ]]
        grep -Fxi 'PRATA QA OK INSTALL' "$disk_log"
        ;;
    *) fail "Caso inválido: $mode" ;;
esac
exec 9>"$qa/vm.lock"
flock -xn 9 || fail 'Uma VM já está rodando neste QA_ROOT.'
if [[ $mode == install-dual && -f $case_dir/prata-dual.raw ]]; then
    [[ -s $case_dir/unchanged.log && ! -s $case_dir/installed.log ]]
    python3 "$ops/qa-dual-disk.py" unchanged "$case_dir"
else
    mkdir "$case_dir"
fi
case "$mode" in
    install-dual)
        [[ -f $case_dir/prata-dual.raw ]] || python3 "$ops/qa-dual-disk.py" create "$case_dir"
        disk=(-drive "if=none,id=prata,format=raw,file=$case_dir/prata-dual.raw"
            -device "virtio-blk-pci,drive=prata,serial=PRATA_QA_DUAL")
        ;;
    install) qemu-img create -f qcow2 "$case_dir/prata.qcow2" 100G ;;
    k0|k3) qemu-img create -f qcow2 -F qcow2 -b "$qa/install/prata.qcow2" "$case_dir/prata.qcow2" ;;
esac
if [[ -f $case_dir/prata.qcow2 ]]; then
    boot=''
    [[ $mode == install ]] || boot=,bootindex=1
    disk=(-drive "if=none,id=prata,format=qcow2,file=$case_dir/prata.qcow2"
        -device "virtio-blk-pci,drive=prata,serial=PRATA_QA$boot")
fi
cp "$qa/$template-vars.fd" "$case_dir/vars.fd"
prefix=()
if [[ $mode == revoked || $mode == tampered ]]; then
    prefix=(timeout -k 5 75)
fi
"${prefix[@]}" qemu-system-x86_64 -machine q35,smm=on,accel=kvm -cpu host -smp 4 -m 8192 -nic none \
    -global driver=cfi.pflash01,property=secure,value=on \
    -drive "if=pflash,format=raw,readonly=on,file=$ovmf" \
    -drive "if=pflash,format=raw,file=$case_dir/vars.fd" \
    -device ich9-ahci,id=qa-ahci "${media[@]}" "${disk[@]}" \
    -drive "if=none,id=helper,media=cdrom,format=raw,readonly=on,file=$qa/helper.iso" \
    -device ide-cd,bus=qa-ahci.1,drive=helper -vnc "unix:$sock" \
    -qmp "unix:$case_dir/qmp.sock,server=on,wait=off" -monitor none \
    -serial "file:$case_dir/serial.log" -no-reboot > "$case_dir/qemu.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; rm -f -- "$sock"' EXIT
for ((i=0; i<100; ++i)); do
    [[ -S $sock ]] && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.05
done
if [[ -S $sock ]]; then
    chown -h "$SUDO_UID" "$sock"
    printf 'vncviewer %s\nEvidências: %s\n' "$sock" "$case_dir"
fi
status=0
wait "$pid" || status=$?
if [[ $mode == revoked || $mode == tampered ]]; then
    if [[ $status == 124 ]] && grep -Eiq 'security violation|access denied' "$case_dir/serial.log"; then
        printf 'PRATA_QA_REJEITADO %s %s\n' "$id" "$mode" | tee "$case_dir/result"
    else
        fail "Rejeição de firmware não comprovada ($mode, QEMU=$status). Veja o console e os logs."
    fi
else
    [[ $status == 0 ]] || fail "QEMU retornou $status; veja $case_dir/qemu.log"
fi
