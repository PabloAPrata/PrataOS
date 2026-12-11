#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/../.."
source build/uki-sections.sh
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
printf 'root=live:CDLABEL=PRATA_LIVE\0' > "$work/expected"
objcopy -I binary -O pei-x86-64 -B i386:x86-64 \
    --rename-section .data=.cmdline "$work/expected" "$work/input.efi"
sha256sum "$work/input.efi" > "$work/input.sha256"
prata_dump_uki_sections "$work/input.efi" "$work" ".cmdline=$work/extracted"
cmp "$work/expected" "$work/extracted"
if prata_dump_uki_sections "$work/input.efi" "$work" ".initrd=$work/missing" 2> "$work/missing.log"; then
    printf 'A extração aceitou uma seção PE ausente.\n' >&2
    exit 1
fi
if prata_dump_uki_sections "$work/input.efi" "$work" ".cmdline=$work/extracted"; then
    printf 'A extração aceitou sobrescrever o destino.\n' >&2
    exit 1
fi
sha256sum --strict -c "$work/input.sha256"
[[ -z $(find "$work" -maxdepth 1 -name '.pe-copy.*' -print -quit) ]]
