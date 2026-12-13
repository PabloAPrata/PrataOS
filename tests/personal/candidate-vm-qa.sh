#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/candidate-common.sh"
check_destination
mode=${1:?Use prepare, live, recovery, install, install-dual, check-dual, ventoy-setup, ventoy-trust, ventoy, ventoy-tampered, verity-tampered, k3, k0, revoked, tampered, capture, record-console, record-negative ou report}
shift
ovmf=$(realpath -e -- "${OVMF_CODE:-/usr/share/edk2/OvmfX64/OVMF_CODE.secboot.fd}")
project=$(realpath -e -- "$ops/../..")
corrupt_first_byte() {
    python3 - "$1" <<'PYCODE'
import sys
with open(sys.argv[1], "r+b") as image:
    first = image.read(1)
    if not first:
        raise SystemExit("Fixture vazia")
    image.seek(0)
    image.write(bytes([first[0] ^ 1]))
PYCODE
}
if [[ $mode == prepare ]]; then
    [[ ( $# -ge 1 && $# -le 3 ) && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] || fail 'Uso: candidate-vm-qa.sh prepare RUN [TOOLS_ROOT] [CANDIDATE]'
    id=$1
    sbverify=$(qa_sbverify "${2:-}")
    for tool in qemu-system-x86_64 qemu-img xorriso mcopy mmd mkfs.vfat veritysetup objcopy python3 unsquashfs swtpm; do
        command -v "$tool" >/dev/null || fail "Ferramenta ausente: $tool"
    done
    [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]] || fail 'KVM indisponível.'
    prep=$(bash "$ops/prepare-candidate-qa.sh" "$id" "${3:-}")
    printf '%s\n' "$prep"
    qa=$(sed -n 's/^QA_ROOT=//p' <<< "$prep")
    candidate=$(cat "$qa/candidate")
    run=$destination/runs/$id
    if qa_recovered_candidate "$id" "$candidate"; then
        cert=$candidate/secure-boot-db.pem
        ring=$candidate/release.gpg
        releases=$candidate
    else
        cert=$run/inputs/sb-efi.pem
        ring=$run/inputs/release.gpg
        releases=$run/kernel
    fi
    cmp "$cert" "$candidate/secure-boot-db.pem"
    helper=$qa/helper
    mkdir "$helper" "$qa/extract"
    cp "$ops/qa-guest.sh" "$qa/run" "$helper/"
    cp "$cert" "$helper/secure-boot-db.pem"
    cp "$releases/"{k0,k3}.release "$helper/"
    derived=no
    if [[ $candidate != "$destination/candidates/$id" ]]; then
        derived=yes
        cp "$candidate/proveniencia.txt" "$helper/installer-revision"
    fi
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
        if [[ $derived == yes && $edition == live ]]; then
            payload=$work/payload
            mkdir "$payload"
            for file in SHA256SUMS SHA256SUMS.sig; do
                unsquashfs -cat "$work/data" "opt/prataos/payload/$file" > "$payload/$file"
            done
            # The repackage step compared this exact Target to the nested payload.
            cp --reflink=auto "$candidate/target.squashfs" "$payload/"
            bash "$project/installer/verify-payload.sh" "$payload" "$ring" \
                > "$qa/payload-positive.log" 2>&1
            corrupt_first_byte "$payload/target.squashfs"
            if bash "$project/installer/verify-payload.sh" "$payload" "$ring" \
                > "$qa/payload-negative.log" 2>&1; then
                fail 'Verificador aceitou o payload Target adulterado.'
            fi
            grep -Fx 'target.squashfs: FAILED' "$qa/payload-negative.log"
            rm -- "$payload/target.squashfs"
        fi
        # Corrupt one byte in a disposable extraction, then require a verity mismatch.
        corrupt_first_byte "$work/data"
        if LC_ALL=C veritysetup verify "$work/data" "$work/tree" "$hash" > "$qa/$edition-verity-negative.log" 2>&1; then
            fail "dm-verity aceitou $edition adulterado."
        fi
        grep -Eiq 'verification failed|verification of data area failed' "$qa/$edition-verity-negative.log"
        if [[ $derived == yes && $edition == live ]]; then
            # Keep the genuine signed UKI and the original verity tree on an
            # ISO whose Live SquashFS has one changed byte.
            mkdir -p "$work/negative/LiveOS"
            mv -- "$work/data" "$work/negative/LiveOS/squashfs.img"
            mv -- "$work/tree" "$work/negative/LiveOS/squashfs.verity"
            bash "$project/build/pack-secure-iso.sh" "$work/negative" PRATA_LIVE \
                "$work/BOOTX64.EFI" "$qa/verity-tampered.iso"
            sha256sum -- "$qa/verity-tampered.iso" >> "$qa/inputs.sha256"
            rm -- "$work/negative/LiveOS/"{squashfs.img,squashfs.verity}
        else
            rm -- "$work/data" "$work/tree"
        fi
        rm -- "$work/objcopy.efi"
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
    if [[ $derived == yes ]]; then
        # Replace only the ESP in a copy. Replaying the layout with xorriso
        # can produce overlapping GPT partitions on this specific hybrid ISO.
        bash "$ops/qa-replace-esp.sh" "$candidate/prata-personal-live.iso" \
            "$qa/tampered.fat" "$qa/ventoy-tampered.iso"
        xorriso -osirrox on -indev "$qa/ventoy-tampered.iso" -extract /boot/efi.img "$work/ventoy-readback.fat"
        cmp "$qa/tampered.fat" "$work/ventoy-readback.fat"
        sha256sum -- "$qa/ventoy-tampered.iso" >> "$qa/inputs.sha256"
    fi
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
if [[ $mode == ventoy-trust ]]; then
    [[ $# == 1 && -s $qa/ventoy-setup/usb.sha256 && -f $1 ]]
    exec 9>"$qa/vm.lock"
    flock -xn 9 || fail 'Encerre a VM antes de preparar as variáveis.'
    [[ ! -e $qa/ventoy-vars.fd ]]
    cp -- "$1" "$qa/microsoft-uefi-ca-2023.cer"
    ca=$qa/microsoft-uefi-ca-2023.cer
    openssl x509 -inform DER -in "$ca" -noout -subject -nameopt RFC2253 |
        grep -Eq '(^subject=|,)CN=Microsoft UEFI CA 2023(,|$)' ||
        fail 'Informe o certificado DER oficial Microsoft UEFI CA 2023 para aplicações de terceiros.'
    fingerprint=$(openssl x509 -inform DER -in "$ca" -noout -fingerprint -sha1)
    [[ ${fingerprint#*=} == "B5:EE:B4:A6:70:60:48:07:3F:0E:D2:96:E7:F5:80:A7:90:B5:9E:AA" ]] ||
        fail 'Fingerprint publicado pela Microsoft diverge.'
    vars=${OVMF_VARS:-/usr/share/edk2/OvmfX64/OVMF_VARS.fd}
    sha256sum --strict --quiet -c "$qa/inputs.sha256"
    awk -v vars="$(realpath -e "$vars")" '$2==vars {found=1} END {exit !found}' "$qa/inputs.sha256"
    python3 "$ops/ovmf-vars.py" "$vars" "$qa/ventoy-vars.fd" "$qa/platform.cer" \
        "$qa/prata.cer" "$qa/revoked.cer" "$qa/microsoft-uefi-ca-2023.cer"
    sha256sum -- "$qa/"{ventoy-vars.fd,microsoft-uefi-ca-2023.cer} >> "$qa/inputs.sha256"
    printf 'Confiança adicional gravada somente no arquivo OVMF %s\n' "$qa/ventoy-vars.fd"
    exit
fi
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
    if [[ -f $qa/helper/installer-revision ]]; then
        for case in verity-tampered ventoy-tampered; do
            grep -Fx "PRATA_QA_REJEITADO $id $case" "$qa/$case/result"
            sha256sum --strict -c "$qa/$case/console-review.sha256"
        done
        [[ -s $qa/install/summary.ppm && -s $qa/install-dual/summary.ppm &&
            -s $qa/install-dual/calamares.ppm && -s $qa/k3/keyboard.ppm && -s $qa/ventoy/evidence.ppm ]]
        for review in "$qa/k3/keyboard-review.sha256" "$qa/ventoy/console-review.sha256"; do
            if [[ -s $review ]]; then sha256sum --strict -c "$review"; fi
        done
        grep -Fx 'PRATA QA OK KEYBOARD' "$qa/k3/keyboard.txt"
        grep -Fx 'PRATA QA OK VENTOY' "$qa/ventoy/console.txt"
        grep -Fx 'target.squashfs: FAILED' "$qa/payload-negative.log"
        sha256sum --strict --quiet -c "$qa/inputs.sha256"
    fi
    printf 'QA_VM_EVIDENCIAS=OK QA_ROOT=%s\n' "$qa"
    exit
fi
console_paths() {
    local case=$1
    console=''
    case "$case" in
        calamares) case_dir=$qa/install; screenshot=$case_dir/calamares.ppm ;;
        summary) case_dir=$qa/install; screenshot=$case_dir/summary.ppm ;;
        dual-summary) case_dir=$qa/install-dual; screenshot=$case_dir/summary.ppm ;;
        dual-calamares) case_dir=$qa/install-dual; screenshot=$case_dir/calamares.ppm ;;
        k0|k3) case_dir=$qa/$case; screenshot=$case_dir/refind.ppm ;;
        keyboard)
            case_dir=$qa/k3
            screenshot=$case_dir/keyboard.ppm
            console=$case_dir/keyboard
            ;;
        live|install|ventoy)
            case_dir=$qa/$case
            screenshot=$case_dir/evidence.ppm
            console=$case_dir/console
            ;;
        revoked|tampered|verity-tampered|ventoy-tampered)
            case_dir=$qa/$case
            screenshot=$case_dir/rejection.ppm
            ;;
        *) fail "Captura inválida: $case" ;;
    esac
}
if [[ $mode == record-console ]]; then
    [[ $# == 1 && -t 0 ]]
    console_paths "$1"
    [[ -n $console && -s $screenshot ]] || fail 'Capture primeiro a tela do terminal da VM.'
    expected="PRATA QA OK ${1^^}"
    printf 'Confira o marcador na captura %s. Digite a linha exibida: ' "$screenshot"
    IFS= read -r observed
    [[ $observed == "$expected" ]] || fail 'A captura ainda não foi aprovada.'
    sha256sum -- "$screenshot" > "$console-review.sha256"
    printf '%s\n' "$observed" > "$console.txt"
    exit
fi
if [[ $mode == record-negative ]]; then
    [[ $# == 1 && -t 0 ]]
    console_paths "$1"
    [[ $screenshot == */rejection.ppm && -s $screenshot ]] || fail 'Capture a rejeição na tela da VM.'
    printf 'Transcreva a mensagem de rejeição exibida na captura %s: ' "$screenshot"
    IFS= read -r observed
    pattern='security violation|access denied|verification failed|bad shim signature'
    if [[ $1 == verity-tampered ]]; then
        pattern='dm[- ]verity.*(corrupt|fail)|device-mapper: verity.*(corrupt|fail)'
    fi
    grep -Eiq "$pattern" <<< "$observed" || fail 'A mensagem não comprova rejeição criptográfica.'
    printf '%s\n' "$observed" > "$case_dir/rejection.txt"
    sha256sum -- "$screenshot" "$case_dir/rejection.txt" > "$case_dir/console-review.sha256"
    printf 'PRATA_QA_REJEITADO %s %s\n' "$id" "$1" | tee "$case_dir/result"
    exit
fi
if [[ $mode == capture ]]; then
    [[ $# == 1 ]]
    console_paths "$1"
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
    if [[ -n $console ]]; then
        rm -f -- "$console.txt" "$console-review.sha256"
        if command -v tesseract >/dev/null &&
            tesseract "$screenshot" "$console" -l eng --psm 11 &&
            grep -Fxi "PRATA QA OK ${1^^}" "$console.txt"; then
            printf 'PRATA QA OK %s\n' "${1^^}" > "$console.txt"
            printf 'Marcador reconhecido por OCR.\n'
        else
            rm -f -- "$console.txt"
            printf 'Captura salva em %s. Confira-a com record-console.\n' "$screenshot"
        fi
    fi
    exit
fi
ventoy_archive=''
if [[ $mode == ventoy-setup ]]; then
    [[ $# == 2 && -f $2 && -f $qa/ventoy-tampered.iso ]] ||
        fail 'Uso: ventoy-setup QA_ROOT DIRETORIO_VNC VENTOY_LINUX_TAR'
    ventoy_archive=$(realpath -e -- "$2")
    printf '%s  %s\n' 7eaa775fc5ecaef75ee81b5f0e98c976560db8e1d4032190ea8d70144da1e4a9 \
        "$ventoy_archive" | sha256sum --strict -c -
else
    [[ $# == 1 ]] || fail 'Informe o diretório local para o console VNC.'
fi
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
    live|recovery|install|install-dual|revoked|ventoy-setup)
        edition=$mode
        case "$mode" in recovery|ventoy-setup) edition=recovery ;; *) edition=live ;; esac
        iso=$candidate/prata-personal-$edition.iso
        (cd "$candidate"
            awk -v name="./prata-personal-$edition.iso" '$2==name {print; ++n} END{exit n!=1}' SHA256SUMS |
                sha256sum --strict -c -)
        media=(-drive "if=none,id=livecd,media=cdrom,format=raw,readonly=on,file=$iso"
            -device ide-cd,bus=qa-ahci.0,drive=livecd,bootindex=1)
        [[ $mode != revoked ]] || template=revoked
        ;;
    ventoy|ventoy-tampered)
        sha256sum --strict --quiet -c "$qa/ventoy-setup/usb.sha256"
        [[ -f $qa/ventoy-vars.fd ]]
        template=ventoy
        disk=(-device qemu-xhci,id=usb3
            -drive "if=none,id=vtoy,format=qcow2,readonly=on,file=$qa/ventoy-setup/usb.qcow2"
            -device usb-storage,bus=usb3.0,drive=vtoy,serial=PRATA_VENTOY_QA,bootindex=1)
        ;;
    verity-tampered)
        [[ -f $qa/verity-tampered.iso ]]
        media=(-drive "if=none,id=negative,media=cdrom,format=raw,readonly=on,file=$qa/verity-tampered.iso"
            -device ide-cd,bus=qa-ahci.0,drive=negative,bootindex=1)
        ;;
    tampered)
        media=(-drive "if=none,id=negative,format=raw,readonly=on,file=$qa/tampered.fat"
            -device virtio-blk-pci,drive=negative,bootindex=1)
        ;;
    k0|k3)
        disk_log=$qa/install/console.txt
        [[ -f $qa/install/prata.qcow2 && -f $qa/install/vars.fd && -s $qa/install/calamares.ppm && -s $disk_log ]]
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
    ventoy-setup)
        qemu-img create -f qcow2 "$case_dir/usb.qcow2" 32G
        assets=$case_dir/setup
        mkdir "$assets"
        cp -- "$ops/qa-ventoy-guest.sh" "$assets/"
        cp -- "$ventoy_archive" "$assets/ventoy-1.1.19-linux.tar.gz"
        live_iso=$candidate/prata-personal-live.iso
        # Both images are delivered as read-only virtual block drives, and
        # the only writable guest disk is the USB QCOW2 just created above.
        for variant in valid invalid; do
            image=$live_iso
            [[ $variant != invalid ]] || image=$qa/ventoy-tampered.iso
            sha256sum -- "$image" | cut -d' ' -f1 > "$assets/$variant.sha256"
            disk+=(-drive "if=none,id=$variant,format=raw,readonly=on,file=$image"
                -device "virtio-blk-pci,drive=$variant,serial=PRATA_VTOY_$variant")
        done
        xorriso -as mkisofs -quiet -R -V PRATA_VTOY_SETUP -o "$case_dir/setup.iso" "$assets"
        disk+=(-device qemu-xhci,id=usb3
            -drive "if=none,id=vtoy,format=qcow2,file=$case_dir/usb.qcow2"
            -device usb-storage,bus=usb3.0,drive=vtoy,serial=PRATA_VENTOY_QA
            -drive "if=none,id=setup,format=raw,media=cdrom,readonly=on,file=$case_dir/setup.iso"
            -device ide-cd,bus=qa-ahci.2,drive=setup)
        ;;
    install-dual)
        [[ -f $case_dir/prata-dual.raw ]] || python3 "$ops/qa-dual-disk.py" create "$case_dir"
        disk=(-drive "if=none,id=prata,format=raw,file=$case_dir/prata-dual.raw"
            -device "virtio-blk-pci,drive=prata,serial=PRATA_QA_DUAL")
        ;;
    install) qemu-img create -f qcow2 "$case_dir/prata.qcow2" 100G ;;
    k0|k3) qemu-img create -f qcow2 -F qcow2 -b "$qa/install/prata.qcow2" "$case_dir/prata.qcow2" ;;
esac
if [[ -f $case_dir/prata.qcow2 ]]; then
    disk=(-drive "if=none,id=prata,format=qcow2,file=$case_dir/prata.qcow2"
        -device "virtio-blk-pci,drive=prata,serial=PRATA_QA")
fi
if [[ $mode == ventoy-tampered ]]; then
    [[ -s $qa/ventoy/console.txt && -f $qa/ventoy/vars.fd ]]
    grep -Fx 'PRATA QA OK VENTOY' "$qa/ventoy/console.txt"
    cp -- "$qa/ventoy/vars.fd" "$case_dir/vars.fd"
elif [[ $mode == k0 || $mode == k3 ]]; then
    # Use the actual post-installation BootOrder, without QEMU bootindex overrides.
    cp -- "$qa/install/vars.fd" "$case_dir/vars.fd"
else
    cp -- "$qa/$template-vars.fd" "$case_dir/vars.fd"
fi
reboot=(-no-reboot)
# MokManager may reboot once inside OVMF during the Ventoy positive control.
if [[ $mode == ventoy ]]; then reboot=(); fi
prefix=()
case "$mode" in
    revoked|tampered) prefix=(timeout -k 5 180) ;;
    verity-tampered|ventoy-tampered) prefix=(timeout -k 5 360) ;;
esac
case "$mode" in
    k0|k3) cp -a -- "$qa/install/tpm" "$case_dir/tpm" ;;
    *) mkdir -p -m 700 -- "$case_dir/tpm" ;;
esac
swtpm socket --tpm2 --tpmstate "dir=$case_dir/tpm" --ctrl "type=unixio,path=$case_dir/tpm.sock" \
    > "$case_dir/swtpm.log" 2>&1 &
tpm_pid=$!
cleanup_vm() {
    if [[ -n ${pid:-} ]]; then kill "$pid" 2>/dev/null || true; fi
    kill "$tpm_pid" 2>/dev/null || true
    wait "$tpm_pid" 2>/dev/null || true
    rm -f -- "$sock"
}
trap cleanup_vm EXIT
for ((i=0; i<100; ++i)); do
    [[ -S $case_dir/tpm.sock ]] && break
    kill -0 "$tpm_pid" 2>/dev/null || break
    sleep 0.05
done
[[ -S $case_dir/tpm.sock ]] || fail 'O TPM descartável da VM não iniciou.'
"${prefix[@]}" qemu-system-x86_64 -machine q35,smm=on,accel=kvm -cpu host -smp 4 -m 8192 -nic none \
    -global driver=cfi.pflash01,property=secure,value=on \
    -drive "if=pflash,format=raw,readonly=on,file=$ovmf" \
    -drive "if=pflash,format=raw,file=$case_dir/vars.fd" \
    -device ich9-ahci,id=qa-ahci "${media[@]}" "${disk[@]}" \
    -drive "if=none,id=helper,media=cdrom,format=raw,readonly=on,file=$qa/helper.iso" \
    -device ide-cd,bus=qa-ahci.1,drive=helper -vnc "unix:$sock" \
    -chardev "socket,id=qatpm,path=$case_dir/tpm.sock" -tpmdev emulator,id=tpm0,chardev=qatpm \
    -device tpm-tis,tpmdev=tpm0 \
    -qmp "unix:$case_dir/qmp.sock,server=on,wait=off" -monitor none \
    -serial "file:$case_dir/serial.log" "${reboot[@]}" > "$case_dir/qemu.log" 2>&1 &
pid=$!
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
case "$mode" in
    revoked|tampered|verity-tampered|ventoy-tampered)
        if [[ -s $case_dir/result ]]; then
            grep -Fx "PRATA_QA_REJEITADO $id $mode" "$case_dir/result"
        elif [[ $mode == revoked || $mode == tampered ]] &&
                grep -Eiq 'security violation|access denied' "$case_dir/serial.log"; then
            printf 'PRATA_QA_REJEITADO %s %s\n' "$id" "$mode" | tee "$case_dir/result"
        else
            fail "Rejeição pendente ($mode, QEMU=$status). Use a captura e record-negative."
        fi
        ;;
    ventoy-setup)
        [[ $status == 0 ]]
        tr -d '\r' < "$case_dir/serial.log" | grep -Fx 'PRATA_QA_VENTOY_USB=OK version=1.1.19 policy=1'
        sha256sum -- "$case_dir/usb.qcow2" > "$case_dir/usb.sha256"
        ;;
    *)
        [[ $status == 0 ]] || fail "QEMU retornou $status; veja $case_dir/qemu.log"
        ;;
esac
