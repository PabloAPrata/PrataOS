#!/usr/bin/env bash
set -euo pipefail
inputs=${run:?}/inputs
bundle=$(realpath -e -- "${1:?Informe o bundle de distfiles}")
[[ $bundle != "$run" && $bundle != "$run/"* ]]
cd "$bundle"
gpgv --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
mkdir "$inputs/distfiles"
count=0
while read -r digest file extra; do
    [[ -z $extra && $digest =~ ^[[:xdigit:]]{64}$ &&
        $file =~ ^\./[[:alnum:]_+@-][[:alnum:]_.+@-]*$ && -f $file && ! -L $file ]]
    printf '%s  %s\n' "$digest" "$file" | sha256sum --strict -c -
    cp --reflink=auto -- "$file" "$inputs/distfiles/${file#./}"
    ((count += 1))
done < SHA256SUMS
(( count > 0 ))
cp -- SHA256SUMS "$inputs/distfiles.sha256"
cp -- SHA256SUMS.sig "$inputs/distfiles.sha256.sig"
(cd "$inputs/distfiles"; sha256sum --strict --quiet -c ../distfiles.sha256)
