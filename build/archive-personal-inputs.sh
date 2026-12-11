#!/usr/bin/env bash
# Read a completed RUN and publish a separate, signed archive of build inputs.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../tests/personal/candidate-common.sh"
check_destination
[[ ( $# == 5 || $# == 6 ) && $1 =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] ||
    fail 'Uso: archive-personal-inputs.sh RUN DESTINO SEED_ROOT TOOLS_ROOT RELEASE_GNUPGHOME [DISTFILES_REQUIRED]'
id=$1
parent=$(realpath -e -- "$2")
seeds=$(realpath -e -- "$3")
tools=$(realpath -e -- "$4")
signer=$(realpath -e -- "$5")
required=''
if [[ $# == 6 ]]; then required=$(realpath -e -- "$6"); fi
project=$(realpath -e -- "$ops/../..")
run=$destination/runs/$id
inputs=$run/inputs
candidate=$destination/candidates/$id
[[ -f $run/test.ok && $(cat "$inputs/secure-boot") == signed ]]
[[ $parent != / && $parent != "$destination" && $parent != "$destination/"* &&
    $parent != "$project" && $parent != "$project/"* ]] || fail 'Use um destino externo ao checkout e ao BUILD_ROOT.'
for dir in "$parent" "$seeds" "$tools" "$signer"; do
    [[ -d $dir && $(stat -c '%u:%a' "$dir") == 0:700 ]] || fail "Diretório precisa ser root:0700: $dir"
done
exec 8<"$destination/build.lock"
flock -sn 8 || fail 'Há um build em andamento.'
exec 9>"$parent/.archive.lock"
flock -xn 9 || fail 'Outro arquivamento usa o mesmo destino.'
final=$parent/prata-inputs-$id
[[ ! -e $final && ! -L $final ]] || fail 'Já existe um arquivo para esse RUN.'
stage=$(mktemp -d "$parent/.prata-inputs-$id.XXXXXXXX")
printf 'ARCHIVE_STAGING=%s\n' "$stage"
key=$(cat "$inputs/release-key")
[[ $key =~ ^[[:xdigit:]]{40}$ ]]
commit=$(cat "$run/commit")
[[ $commit =~ ^[0-9a-f]{40}$ && $id == "${commit:0:12}".* ]]
git_check=(git -c "safe.directory=$project" -C "$project")
snapshot=$("${git_check[@]}" show "$commit:manifests/gentoo-repository.lock" | sed -n 's/^snapshot_commit=//p')
read -r actual_snapshot _ < "$inputs/gentoo/metadata/timestamp.commit"
[[ $snapshot =~ ^[0-9a-f]{40}$ && $snapshot == "$actual_snapshot" ]]
if [[ -t 0 ]]; then GPG_TTY=$(tty); export GPG_TTY; fi
verify_release_signature() {
    gpgv --status-fd 1 --keyring "$inputs/release.gpg" "$1" "$2" |
        awk -v key="${key^^}" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END {exit !ok}'
}
verify_release_signature "$candidate/SHA256SUMS.sig" "$candidate/SHA256SUMS"
(cd "$candidate"
    awk '$2=="./inputs.sha256" {print; ++n} END {exit n!=1}' SHA256SUMS | sha256sum --strict -c -
)
cmp "$candidate/inputs.sha256" "$inputs/SHA256SUMS"
(cd "$inputs"; sha256sum --strict --quiet -c SHA256SUMS)
gpgv --status-fd 1 --keyring "$inputs/gentoo.gpg" "$inputs/stage3.asc" "$inputs/stage3" |
    awk '$2=="VALIDSIG" && ($3=="13EBBDBEDE7A12775DFDB1BABB572E0E2D182910" ||
          $NF=="13EBBDBEDE7A12775DFDB1BABB572E0E2D182910") {ok=1} END {exit !ok}'
(cd "$inputs/gentoo"; find . -type f -print0 | sort -z | xargs -0 sha256sum) |
    sha256sum | cmp - "$inputs/repository.sha256"

copy_checked() {
    local from=$1 to=$2
    [[ -f $from && ! -L $from && $(realpath -e -- "$from") == "$from" ]]
    install -d -- "${to%/*}"
    cp --reflink=auto -- "$from" "$to"
}
for file in stage3 stage3.asc gentoo.gpg release.gpg release-key cpu-flags nvidia-policy k3-experiment \
    repository.sha256 k0.tar.zst k1.tar.zst k2.tar.zst secure-boot sb-efi.pem sb-module.pem sb-refind.efi sb-stub.efi; do
    (cd "$inputs"; awk -v name="$file" '$2==name {print; ++n} END{exit n!=1}' SHA256SUMS | sha256sum --strict --quiet -c -)
    copy_checked "$inputs/$file" "$stage/inputs/$file"
    cmp -- "$inputs/$file" "$stage/inputs/$file"
done
copy_checked "$candidate/inputs.sha256" "$stage/reference/inputs.sha256"
copy_checked "$candidate/SHA256SUMS" "$stage/reference/SHA256SUMS"
copy_checked "$candidate/SHA256SUMS.sig" "$stage/reference/SHA256SUMS.sig"
(
    cd "$candidate"
    for file in target-packages.tsv replay-packages.tsv live-packages.tsv recovery-packages.tsv target.squashfs; do
        awk -v name="./$file" '$2==name {print; ++n} END {exit n!=1}' SHA256SUMS | sha256sum --strict --quiet -c -
        [[ $file == target.squashfs ]] || copy_checked "$candidate/$file" "$stage/reference/$file"
    done
    unsquashfs -cat target.squashfs var/lib/portage/world > "$stage/reference/world"
    [[ -s $stage/reference/world ]]
)
tar -C "$inputs/gentoo" -cf - . | zstd -T2 -q -o "$stage/gentoo.tar.zst"
zstd -tq "$stage/gentoo.tar.zst"
# Verify the archived bytes and symlink destinations against the source tree.
tar --zstd -df "$stage/gentoo.tar.zst" -C "$inputs/gentoo"

for tree in target live recovery; do
    bundle=$seeds/$tree
    verify_release_signature "$bundle/SHA256SUMS.sig" "$bundle/SHA256SUMS"
    count=0
    while read -r digest file extra; do
        [[ -z $extra && $digest =~ ^[[:xdigit:]]{64}$ && $file != */../* && $file != */./* ]]
        case "$file" in
            ./build.txt|./inventory.tsv|./sem-binario.txt|./origin-Packages) ;;
            ./binpkgs/*.gpkg.tar)
                [[ $file =~ ^\./binpkgs/[[:alnum:]_.+/-]+\.gpkg\.tar$ ]]
                ((count += 1))
                ;;
            *) fail "Arquivo inesperado na seed de $tree: $file" ;;
        esac
        copy_checked "$bundle/${file#./}" "$stage/seeds/$tree/${file#./}"
    done < "$bundle/SHA256SUMS"
    (( count > 0 ))
    for file in SHA256SUMS SHA256SUMS.sig; do
        copy_checked "$bundle/$file" "$stage/seeds/$tree/$file"
    done
    (cd "$stage/seeds/$tree"; sha256sum --strict --quiet -c SHA256SUMS)
    verify_release_signature "$stage/seeds/$tree/SHA256SUMS.sig" "$stage/seeds/$tree/SHA256SUMS"
    grep -Fxq "tree=$tree" "$stage/seeds/$tree/build.txt"
    grep -Fxq "snapshot=$snapshot" "$stage/seeds/$tree/build.txt"
done

# Archive just the tool bundle's known public payload. Its local manifest is
# the receipt of the earlier authenticated preparation, not an upstream signature.
while read -r digest file extra; do
    [[ -z $extra && $digest =~ ^[[:xdigit:]]{64}$ && $file != */../* && $file != */./* ]]
    case "$file" in
        bin/ukify|bin/sbsign|bin/sbverify|lib/ukify.py|lib/pefile.py|efi/linuxx64.efi.stub|efi/refind_x64.efi) ;;
        inputs/*|lib/ordlookup/*.py)
            [[ $file =~ ^inputs/(systemd-[[:alnum:]_.+-]+\.tar\.gz|pefile-[[:alnum:]_.+-]+\.tar\.gz|sbsigntools-[[:alnum:]_.+-]+\.gpkg\.tar|refind-bin-[[:alnum:]_.+-]+\.zip)$ ||
                $file =~ ^lib/ordlookup/[[:alnum:]_]+\.py$ ]]
            ;;
        *) fail "Arquivo inesperado nas ferramentas EFI: $file" ;;
    esac
    copy_checked "$tools/$file" "$stage/efi-tools/$file"
done < "$tools/SHA256SUMS"
copy_checked "$tools/SHA256SUMS" "$stage/efi-tools/SHA256SUMS"
(cd "$stage/efi-tools"; sha256sum --strict --quiet -c SHA256SUMS)
cmp "$stage/efi-tools/efi/linuxx64.efi.stub" "$stage/inputs/sb-stub.efi"
cmp "$stage/efi-tools/efi/refind_x64.efi" "$stage/inputs/sb-refind.efi"
for tool in ukify sbsign sbverify; do [[ -x $stage/efi-tools/bin/$tool ]]; done

mkdir "$stage/distfiles" "$stage/overlay"
"${git_check[@]}" archive "$commit" overlays/prata-desktop | tar -xf - -C "$stage/overlay"
python3 "$project/build/archive-distfiles.py" "$stage/distfiles" "$inputs/gentoo" \
    "$stage/overlay/overlays/prata-desktop" "$required" "$inputs/distfiles" \
    "$run/package-cache/"{target,live,recovery}/distfiles \
    > "$stage/distfiles.sha512" 2> "$stage/distfiles-audit.log"
if [[ -n $required ]]; then
    install -m600 -- "$required" "$stage/distfiles.required"
fi
(cd "$stage/distfiles"
    sha512sum --strict --quiet -c ../distfiles.sha512
    find . -maxdepth 1 -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
    gpg --batch --homedir "$signer" --local-user "$key" --detach-sign SHA256SUMS
)
verify_release_signature "$stage/distfiles/SHA256SUMS.sig" "$stage/distfiles/SHA256SUMS"
printf 'run=%s\nrecipe=%s\nsnapshot=%s\nrelease_key=%s\n' "$id" "$commit" "$snapshot" "$key" > "$stage/archive.txt"
(cd "$stage"
    find . -type f ! -path ./SHA256SUMS ! -path ./SHA256SUMS.sig -print0 |
        sort -z | xargs -0 sha256sum > SHA256SUMS
    gpg --batch --homedir "$signer" --local-user "$key" --detach-sign SHA256SUMS
)
bash "$project/build/verify-personal-archive.sh" "$stage" "$inputs/release.gpg" "$key"
mv -T -- "$stage" "$final"
printf 'ARCHIVE_OK=%s\n' "$final"
