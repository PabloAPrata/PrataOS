#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/../.."
mkdir -p .cache
work=$(mktemp -d .cache/prata-recovery-test.XXXXXXXX)
trap 'rm -r -- "$work"' EXIT
export LC_ALL=C

mkdir -p "$work/ld-root/etc/ld.so.conf.d"
printf 'include ld.so.conf.d/*.conf\n' > "$work/ld-root/etc/ld.so.conf"
if ldconfig -N -X -r "$work/ld-root" -f /etc/ld.so.conf > "$work/relative.log" 2>&1; then
    printf 'Este ldconfig já aceita include relativo.\n'
else
    grep -Fq 'need absolute file name for configuration file when using -r' "$work/relative.log"
fi
bash boot/prata-ldconfig.sh -r "$work/ld-root" -f /etc/ld.so.conf
grep -Fxq 'include /etc/ld.so.conf.d/*.conf' "$work/ld-root/etc/ld.so.conf"
[[ -s $work/ld-root/etc/ld.so.cache ]]

if [[ $(stat -f -c %T "$work") != btrfs ]]; then
    printf 'Teste de reflink dispensado neste filesystem. O build exige Btrfs.\n'
    exit
fi
source build/phase-checkpoint.sh
run=$work/run
mkdir -p "$run"/{logs,output,roots/target}
printf '1\n' > "$run/roots/target/original"
prata_checkpoint_save stage4 roots/target output media
printf '2\n' > "$run/roots/target/original"
mkdir "$run/media"
prata_checkpoint_restore stage4
[[ $(cat "$run/roots/target/original") == 1 && ! -e $run/media ]]
grep -Fxq 2 "$run"/logs/stage4-rollback.*/partial/roots/target/original

prata_checkpoint_merge packages-target target touch "$run/first"
prata_checkpoint_merge packages-target target touch "$run/second"
[[ -f $run/first && ! -e $run/second ]]
