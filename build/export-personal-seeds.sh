#!/usr/bin/env bash
# Export exact audited instances from a completed candidate, without touching it.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../tests/personal/candidate-common.sh"
check_destination
[[ $# == 3 && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: export-personal-seeds.sh RUN BASE_GENTOO_PUBLICA RELEASE_GNUPGHOME'
run=$destination/runs/$1
candidate=$destination/candidates/$1
trust=$(realpath -e -- "$2")
release_home=$(realpath -e -- "$3")
[[ $(stat -c '%u:%a' "$release_home") == 0:700 ]]
[[ -f $run/test.ok ]]
exec 8<"$destination/build.lock"
flock -sn 8 || fail 'Outro processo usa o BUILD_ROOT.'
key=$(cat "$run/inputs/release-key")
(
    cd "$candidate"
    gpgv --status-fd 1 --keyring "$run/inputs/release.gpg" SHA256SUMS.sig SHA256SUMS |
        awk -v key="${key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
    sha256sum --strict --quiet -c SHA256SUMS
)
read -r snapshot _ < "$run/inputs/gentoo/metadata/timestamp.commit"
[[ $snapshot =~ ^[0-9a-f]{40}$ ]]
policy=$(portageq envvar GPG_VERIFY_USER_DROP GPG_VERIFY_GROUP_DROP)
mapfile -t settings <<< "$policy"
[[ ${#settings[@]} == 2 ]]
uid=$(getent passwd "${settings[0]}" | cut -d: -f3)
gid=$(getent group "${settings[1]}" | cut -d: -f3)
[[ $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[1-9][0-9]*$ ]]
[[ -f $trust/trustdb.gpg && ( -f $trust/pubring.kbx || -f $trust/pubring.gpg ) ]]
scratch=$(mktemp -d /tmp/prata-public-gpg.XXXXXXXX)
trap 'rm -r -- "$scratch"' EXIT
chmod 0711 "$scratch"
install -d -m700 -o "$uid" -g "$gid" "$scratch/gnupg"
for file in pubring.kbx pubring.gpg trustdb.gpg; do
    [[ ! -L $trust/$file ]]
    [[ ! -f $trust/$file ]] || install -m600 -o "$uid" -g "$gid" "$trust/$file" "$scratch/gnupg/$file"
done
seed=$(mktemp -d "$destination/prata-seeds.XXXXXXXX")
printf 'SEED_ROOT=%s\n' "$seed"
python3 "$ops/../../build/select-personal-seeds.py" "$run" "$candidate" "$seed" "$snapshot" "$scratch/gnupg" |
    tee "$seed/selection.log"
if [[ -t 0 ]]; then export GPG_TTY=$(tty); fi
for tree in target live recovery; do
    (
        cd "$seed/$tree"
        sha256sum --strict --quiet -c SHA256SUMS
        gpg --batch --homedir "$release_home" --local-user "$key" --detach-sign \
            --output SHA256SUMS.sig SHA256SUMS
        gpgv --keyring "$run/inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
    )
done
printf 'SEEDS_AUTENTICADOS=OK SEED_ROOT=%s\n' "$seed"
