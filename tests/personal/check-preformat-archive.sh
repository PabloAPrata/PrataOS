#!/usr/bin/env bash
set -euo pipefail
source build/preformat-archive-tar.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/source" "$work/restored"
printf 'fixture\n' > "$work/source/arquivo"
chmod 640 "$work/source/arquivo"
ln "$work/source/arquivo" "$work/source/hardlink"
ln -s arquivo "$work/source/symlink"
truncate -s 1M "$work/source/esparso"
printf 'dados' | dd of="$work/source/esparso" bs=1 seek=32768 conv=notrunc status=none
if command -v setfacl >/dev/null && command -v setfattr >/dev/null; then
    setfacl -m u:65534:r-- "$work/source/arquivo"
    setfattr -n user.prata-fixture -v valor "$work/source/arquivo"
fi
prata_backup_tar "$work/source" > "$work/first.tar"
prata_backup_tar "$work/source" > "$work/second.tar"
cmp "$work/first.tar" "$work/second.tar"
tar --extract --file="$work/first.tar" --directory="$work/restored" --same-permissions --numeric-owner \
    --acls --xattrs --xattrs-include='*'
cmp "$work/source/arquivo" "$work/restored/arquivo"
cmp "$work/source/esparso" "$work/restored/esparso"
[[ $(stat -c '%a:%u:%g' "$work/source/arquivo") == "$(stat -c '%a:%u:%g' "$work/restored/arquivo")" ]]
[[ $work/restored/arquivo -ef $work/restored/hardlink ]]
[[ $(readlink "$work/restored/symlink") == arquivo ]]
if command -v setfacl >/dev/null && command -v setfattr >/dev/null; then
    diff <(getfacl -ncp "$work/source/arquivo") <(getfacl -ncp "$work/restored/arquivo")
    cmp <(getfattr --absolute-names -n user.prata-fixture --only-values "$work/source/arquivo") \
        <(getfattr --absolute-names -n user.prata-fixture --only-values "$work/restored/arquivo")
fi
printf 'BACKUP_PAX_METADADOS=OK\n'

# Test the two GPG streaming operations with throwaway material on /tmp.
if command -v gpg >/dev/null && command -v zstd >/dev/null && command -v gpgconf >/dev/null; then
    mkdir -m 700 "$work/gpg"
    trap 'gpgconf --homedir "$work/gpg" --kill gpg-agent >/dev/null 2>&1 || :; rm -rf -- "$work"' EXIT
    head -c 48 /dev/urandom | base64 -w0 > "$work/pass"
    args=(--homedir "$work/gpg" --batch --pinentry-mode loopback --passphrase-file "$work/pass" --no-symkey-cache)
    prata_backup_tar "$work/source" | zstd -q -T2 -3 -c |
        gpg "${args[@]}" --symmetric --cipher-algo AES256 --compress-algo none --output "$work/sealed"
    mkfifo "$work/source.pipe" "$work/backup.pipe"
    prata_backup_tar "$work/source" > "$work/source.pipe" &
    source_pid=$!
    (gpg "${args[@]}" --decrypt -- "$work/sealed" | zstd -q -dc) > "$work/backup.pipe" &
    backup_pid=$!
    cmp "$work/source.pipe" "$work/backup.pipe"
    wait "$source_pid"
    wait "$backup_pid"
    (cd "$work"; sha256sum -- sealed > SHA256SUMS; sha256sum --strict -c SHA256SUMS)
    printf 'BACKUP_FLUXO_CIFRADO=OK\n'
fi
