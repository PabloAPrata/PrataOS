#!/usr/bin/env bash
set -euo pipefail
source config/dracut/95prata-verity/prata-live-root.sh
source build/repack-installer-source.sh
source build/repack-recovered-target.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
hash=$(printf '%064d' 0)
cmdline="root=live:CDLABEL=PRATA_LIVE prata.verity=$hash module.sig_enforce=1 lockdown=integrity"
expected="PRATA_LIVE $hash"
printf '%s\0\0' "$cmdline" > "$work/cmdline"
# Reproduce 1ce2f47 without feeding a newline, then exercise the corrected reader.
if tr -d '\000' < "$work/cmdline" | prata_read_live_parameters; then
    printf 'A fixture deixou de reproduzir o erro do leitor anterior.\n' >&2
    exit 1
fi
[[ $(prata_read_uki_live_parameters "$work/cmdline") == "$expected" ]]
printf '%s' "$cmdline" > "$work/cmdline"
[[ $(prata_read_uki_live_parameters "$work/cmdline") == "$expected" ]]
printf '%s\n\0' "$cmdline" > "$work/cmdline"
[[ $(prata_read_uki_live_parameters "$work/cmdline") == "$expected" ]]
printf '%s\0 root=live:CDLABEL=PRATA_RECOVERY' "$cmdline" > "$work/cmdline"
if prata_read_uki_live_parameters "$work/cmdline"; then exit 1; fi
printf '%s\0 prata.verity=%s' "$cmdline" "$hash" > "$work/cmdline"
if prata_read_uki_live_parameters "$work/cmdline"; then exit 1; fi
printf '%s\n' "root=live:CDLABEL=PRATA_LIVE" > "$work/cmdline"
if prata_read_uki_live_parameters "$work/cmdline"; then exit 1; fi
printf 'CMDLINE_UKI_SEM_NEWLINE=OK\n'

# Model a PE with two signers, as in the recovered rEFInd. The opaque payload
# must survive removal of both certificates, including a retry in a new file.
(
    fail() { printf '%s\n' "$*" >&2; exit 1; }
    objdump() {
        local count
        read -r count < "$3"
        printf 'Entry 4 %016d %08d Security Directory\n' "$count" "$count"
    }
    sbattach() {
        local count payload
        { read -r count; read -r payload; } < "$2"
        [[ $count != 0 && $count != 9 ]] || return 1
        printf '%s\n%s\n' "$((count - 1))" "$payload" > "$2"
    }
    sign_efi() {
        local count payload
        { read -r count; read -r payload; } < "$3"
        [[ $count == 0 ]]
        printf '1\n%s\n' "$payload" > "$4"
    }
    printf '2\npayload\n' > "$work/signed.efi"
    prata_replace_efi_signature "$work/signed.efi" cert key "$work/resigned.efi"
    cmp "$work/signed.efi" <(printf '2\npayload\n')
    cmp "$work/resigned.efi" <(printf '1\npayload\n')
    printf '9\ninvalid\n' > "$work/rejected.efi"
    if prata_replace_efi_signature "$work/rejected.efi" cert key "$work/untrusted.efi"; then
        exit 1
    fi
    [[ ! -e $work/untrusted.efi ]]
)
printf 'ROTACAO_EFI_PRESERVA_PAYLOAD=OK\n'

# The generator must work without the parent build's internal base variable.
mkdir -p "$work/build/run" "$work/elsewhere"
touch "$work/build/key"
if env -u base -u BUILD_ROOT run="$work/build/run" SB_EFI_KEY="$work/build/key" \
    bash build/secure-boot-media.sh live > "$work/media.log" 2>&1; then exit 1; fi
grep -Fq 'Informe BUILD_ROOT para validar a chave EFI' "$work/media.log"
for environment in absent inherited; do
    args=(-u base)
    if [[ $environment == inherited ]]; then args=("base=$work/elsewhere"); fi
    if env "${args[@]}" BUILD_ROOT="$work/build" run="$work/build/run" SB_EFI_KEY="$work/build/key" \
        bash build/secure-boot-media.sh live > "$work/media.log" 2>&1; then exit 1; fi
    grep -Fxq 'Chave dentro da árvore de saída.' "$work/media.log"
    [[ ! -e $work/build/run/media ]]
done
if env -u run bash build/personal-dracut.sh "$work/build/run" > "$work/media.log" 2>&1; then exit 1; fi
grep -Fq 'Informe o diretório do RUN para registrar o Dracut' "$work/media.log"
printf 'AMBIENTE_MIDIA_NOUNSET=OK\n'

if command -v rsync >/dev/null; then
    mkdir "$work/reference"
    printf 'abc\n' > "$work/reference/config"
    ln "$work/reference/config" "$work/reference/alias"
    ln -s config "$work/reference/link"
    cp -a -- "$work/reference" "$work/copy"
    prata_compare_live_trees "$work/reference" "$work/copy" "$work/diff"
    printf 'xyz\n' > "$work/copy/config"
    status=0
    prata_compare_live_trees "$work/reference" "$work/copy" "$work/diff" || status=$?
    [[ $status == 42 ]]
    grep -Fq 'Conteúdo divergente:' "$work/diff"
    printf 'abc\n' > "$work/copy/config"
    chmod 700 "$work/copy/config"
    ln -snf outro "$work/copy/link"
    touch "$work/copy/adicionado"
    status=0
    prata_compare_live_trees "$work/reference" "$work/copy" "$work/diff" || status=$?
    [[ $status == 42 ]]
    grep -Fq 'config' "$work/diff"
    grep -Fq 'link' "$work/diff"
    grep -Fq 'adicionado' "$work/diff"
    cp -a -- "$work/reference" "$work/links-expected"
    cp -- "$work/links-expected/config" "$work/links-expected/independente"
    cp -a -- "$work/links-expected" "$work/links-actual"
    ln -f "$work/links-actual/config" "$work/links-actual/independente"
    status=0
    prata_compare_live_trees "$work/links-expected" "$work/links-actual" "$work/diff" || status=$?
    [[ $status == 42 ]]
    grep -Fq 'Hardlink divergente:' "$work/diff"
    printf 'RAIZ_LIVE_VERIFICACAO=OK\n'
fi

if ! command -v xorriso >/dev/null; then
    printf 'Fixture de extração anterior não executada: xorriso ausente.\n'
    exit 0
fi
mkdir -p "$work/tree/boot" "$work/tree/LiveOS" "$work/previous" "$work/good" "$work/bad"
printf 'esp de teste\n' > "$work/tree/boot/efi.img"
printf 'squashfs de teste\n' > "$work/tree/LiveOS/squashfs.img"
printf 'verity de teste\n' > "$work/tree/LiveOS/squashfs.verity"
xorriso -as mkisofs -quiet -R -iso-level 3 -o "$work/fixture.iso" "$work/tree" > "$work/build.log" 2>&1
cp "$work/tree/boot/efi.img" "$work/previous/esp"
cp "$work/tree/LiveOS/squashfs.img" "$work/previous/squashfs"
cp "$work/tree/LiveOS/squashfs.verity" "$work/previous/verity"
prata_reuse_iso_extraction "$work/fixture.iso" "$work/previous" "$work/good" 2> "$work/compare.log"
for file in esp squashfs verity; do cmp -- "$work/previous/$file" "$work/good/$file"; done
# Preserve the length, so a size check alone would accept this change.
printf 'X' | dd of="$work/previous/squashfs" conv=notrunc status=none
if prata_reuse_iso_extraction "$work/fixture.iso" "$work/previous" "$work/bad" 2> "$work/reject.log"; then
    printf 'Reaproveitamento aceitou um SquashFS alterado.\n' >&2
    exit 1
fi
grep -Fx 'Extração anterior diverge da ISO autenticada: /LiveOS/squashfs.img' "$work/reject.log"
printf 'EXTRACAO_ANTERIOR_VERIFICADA=OK\n'

# Model libisoburn's multi-extent report without creating a multi-GiB ISO.
{
    head -c 2048 /dev/zero
    printf fim
} > "$work/multi-file"
truncate -s "$((40 * 2048))" "$work/multi.iso"
printf fim | dd of="$work/multi.iso" bs=2048 seek=32 conv=notrunc status=none
(
    xorriso() {
        printf '%s\n' "File data lba: 0 , 20 , 1 , 2048 , '/file'" \
            "File data lba: 1 , 32 , 1 , 3 , '/file'"
    }
    prata_compare_iso_member "$work/multi.iso" /file "$work/multi-file"
)
