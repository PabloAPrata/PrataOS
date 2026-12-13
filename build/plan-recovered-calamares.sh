#!/usr/bin/env bash
# Run inside a disposable, authenticated clone of the historical Live.
set -euo pipefail
umask 022
export LC_ALL=C MAKEOPTS=-j14
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $EUID == 0 && ( $# == 1 || ( $# == 3 && $2 == --build-approved ) ) ]] ||
    fail 'Uso: plan-recovered-calamares.sh INSUMOS [--build-approved DESTINO_VAZIO]'
inputs=$(realpath -e -- "$1")
destination=''
if [[ $# == 3 ]]; then
    destination=$(realpath -e -- "$3")
    [[ -d $destination && $destination != / && $destination != "$inputs" &&
        $destination != "$inputs/"* && -z $(find "$destination" -mindepth 1 -maxdepth 1 -print -quit) ]] ||
        fail 'Use um diretório de saída novo, separado dos insumos.'
fi
[[ -f /var/db/pkg/app-admin/calamares-3.4.2-r1/SLOT &&
    -f $inputs/overlay/app-admin/calamares/calamares-3.4.2-r2.ebuild &&
    -f $inputs/gentoo-release.gpg && -s $inputs/SHA256SUMS &&
    $(findmnt -nro FSTYPE --target /) == overlay ]] ||
    fail 'Use a Live histórica autenticada com uma camada temporária.'
read -r commit _ < /var/db/repos/gentoo/metadata/timestamp.commit
[[ $commit == c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c ]]
grep -Fxq 'COMMON_FLAGS="-O2 -pipe"' /etc/portage/make.conf

work=$(mktemp -d /var/tmp/prata-portage-plan.XXXXXXXX)
chmod 0755 "$work"
install -d -m 0755 "$work/binpkgs"
install -d -m 0700 "$work/release"
gpg --no-options --batch --homedir "$work/release" --import "$inputs/gentoo-release.gpg"
signers=(13EBBDBEDE7A12775DFDB1BABB572E0E2D182910 D99EAC7379A850BCE47DA5F29E6438C817072058)
export BINPKG_GPG_VERIFY_GPG_HOME="$work/trust" PKGDIR="$work/binpkgs"
uid=$(portageq envvar GPG_VERIFY_USER_DROP)
gid=$(portageq envvar GPG_VERIFY_GROUP_DROP)
[[ -n $uid && -n $gid && $uid != root && $gid != root ]]
install -d -m 0700 -o "$uid" -g "$gid" "$BINPKG_GPG_VERIFY_GPG_HOME"
gpg --no-options --batch --homedir "$work/release" --export "${signers[@]}" > "$work/approved.gpg"
runuser -u "$uid" -g "$gid" -- gpg --no-options --batch --homedir "$BINPKG_GPG_VERIFY_GPG_HOME" --import "$work/approved.gpg"
printf '%s:6:\n' "${signers[@]}" |
    runuser -u "$uid" -g "$gid" -- gpg --no-options --batch --homedir "$BINPKG_GPG_VERIFY_GPG_HOME" --import-ownertrust
runuser -u "$uid" -g "$gid" -- gpg --no-options --batch --homedir "$BINPKG_GPG_VERIFY_GPG_HOME" --check-trustdb

(
    cd -- "$inputs"
    sha256sum --strict --quiet -c SHA256SUMS
    tar --extract --file binpkgs.tar --directory "$PKGDIR" --no-same-owner --no-same-permissions
)
export PORTAGE_REPOSITORIES="[DEFAULT]
main-repo = gentoo
[gentoo]
location = /var/db/repos/gentoo
auto-sync = no
[prata-desktop]
location = $inputs/overlay
masters = gentoo
auto-sync = no"
export BINPKG_FORMAT=gpkg
export FEATURES="-binpkg-ignore-signature binpkg-request-signature binpkg-multi-instance"
emaint --fix binhost
opts=(--color=n --nospinner --ignore-default-opts --oneshot --update --usepkg=y --getbinpkg=n
    --autounmask=n --with-bdeps=y --binpkg-respect-use=y --binpkg-changed-deps=y --jobs=1)
atoms=('=app-admin/calamares-3.4.2-r2::prata-desktop' sys-boot/efibootmgr)
printf 'PRATA_PORTAGE_PLAN_START snapshot=%s MAKEOPTS=%s\n' "$commit" "$MAKEOPTS"
emerge "${opts[@]}" --pretend --verbose --tree "${atoms[@]}" | tee "$work/portage-plan.txt"
printf 'PRATA_PORTAGE_PLAN_OK\n'
[[ -n $destination ]] || exit 0

expected=$(cat <<'EOF'
binary app-crypt/rhash-1.4.6-r1-1 gentoo
binary dev-build/cmake-4.3.5-1 gentoo
binary dev-libs/jsoncpp-1.9.8-2 gentoo
binary dev-libs/libuv-1.52.1-3 gentoo
binary dev-qt/qttools-6.11.3-2 gentoo
binary kde-frameworks/extra-cmake-modules-6.31.0-1 gentoo
ebuild app-admin/calamares-3.4.2-r2 prata-desktop
EOF
)
resolved=$(awk '/^\[(binary|ebuild) / {
    kind=substr($1,2); sub(/^\[[^]]+\][[:space:]]+/, ""); split($1, repo, "::");
    sub(/:.*/, "", repo[1]); print kind, repo[1], repo[2]
}' "$work/portage-plan.txt" | sort)
diff -u <(printf '%s\n' "$expected") <(printf '%s\n' "$resolved") ||
    fail 'Fila divergente da autorização; nenhuma compilação iniciada.'
for file in calamares-3.4.2.tar.gz calamares-3.4.2b-gentoo-patches.patch; do
    (cd "$inputs"; awk -v path="distfiles/$file" '$2==path {print; ++n} END{exit n!=1}' SHA256SUMS |
        sha256sum --strict --quiet -c -)
    install -Dm644 "$inputs/distfiles/$file" "/var/cache/distfiles/$file"
done
printf 'PRATA_CALAMARES_BUILD_START\n'
# The dependency merge continues to require each incoming binpkg signature.
binary_atoms=(=app-crypt/rhash-1.4.6-r1 =dev-build/cmake-4.3.5 =dev-libs/jsoncpp-1.9.8
    =dev-libs/libuv-1.52.1 =dev-qt/qttools-6.11.3 =kde-frameworks/extra-cmake-modules-6.31.0)
emerge "${opts[@]}" --usepkgonly "${binary_atoms[@]}" 2>&1 | tee "$work/portage-build.txt"
# Produce the r2 in an empty export cache from source only. Nothing is imported
# or installed in this step. The signing station authenticates the output next.
export_cache="$work/export"
install -d -m 0755 "$export_cache"
env PKGDIR="$export_cache" FEATURES="$FEATURES -binpkg-request-signature" \
    emerge "${opts[@]}" --usepkg=n --nodeps --buildpkgonly "${atoms[0]}" 2>&1 | tee -a "$work/portage-build.txt"
shopt -s nullglob
files=("$export_cache/app-admin/calamares/"calamares-3.4.2-r2-*.gpkg.tar)
[[ ${#files[@]} == 1 && -f ${files[0]} && ! -L ${files[0]} ]] || fail 'Instância compilada do Calamares ausente ou ambígua.'
package="binpkgs/app-admin/calamares/${files[0]##*/}"
install -Dm644 "${files[0]}" "$destination/$package"
{
    printf 'snapshot=%s\ntree=live\n' "$commit"
    cat /etc/portage/make.conf
} > "$destination/build.txt"
cp -- "$work/portage-plan.txt" "$work/portage-build.txt" "$destination/"
(cd "$destination"; sha256sum -- ./build.txt ./portage-plan.txt ./portage-build.txt "./$package" > SHA256SUMS)
printf 'PRATA_CALAMARES_BUILD_OK\n'
