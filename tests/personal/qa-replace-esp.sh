#!/usr/bin/env bash
# Produce a negative-control copy without rewriting the hybrid ISO geometry.
set -euo pipefail
export LC_ALL=C
[[ $# == 3 ]]
source_iso=$1
replacement=$2
output=$3
[[ -f $source_iso && -f $replacement && ! -e $output && ! -L $output ]]
layout=$(xorriso -indev "$source_iso" -find /boot/efi.img -exec report_lba -- |
    awk -F, '/^File data lba:/ {print $2, $3, $4; ++n} END {exit n!=1}')
read -r start blocks size <<< "$layout"
boot=$(xorriso -indev "$source_iso" -report_el_torito plain |
    awk '/^El Torito boot img .*UEFI/ {print $NF; ++n} END {exit n!=1}')
[[ $start =~ ^[0-9]+$ && $blocks =~ ^[0-9]+$ && $size =~ ^[0-9]+$ &&
    $boot == "$start" && $size == "$(stat -c %s -- "$replacement")" ]]
((start >= 16 && size > 0 && blocks == (size + 2047) / 2048 &&
    (start + blocks) * 2048 <= $(stat -c %s -- "$source_iso")))
cp --reflink=auto -- "$source_iso" "$output"
dd if="$replacement" of="$output" bs=2048 seek="$start" conv=notrunc status=none
