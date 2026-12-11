#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make packages ou make plan-packages}"
case "${1:-}" in
    ''|--plan-only) ;;
    *) exit 2 ;;
esac
reader() { awk '{sub(/\r$/, "")} NF && $1 !~ /^#/ && !seen[$1]++ {print $1}' "$@"; }
# The historical RC1 keeps GNOME Software and its binary Firefox.
mapfile -t target < <(reader packages/base.txt packages/gnome.txt packages/gnome-physical.txt |
    grep -vxE 'gnome-extra/gnome-software|www-client/firefox-bin')
mapfile -t live < <(reader packages/base.txt packages/gnome.txt packages/gnome-live.txt |
    grep -vx 'gnome-extra/gnome-software')
live+=(dev-qt/qttranslations:6 app-dicts/myspell-pt-br)
mapfile -t recovery < <(reader packages/gnome-recovery.txt)
if [[ $(cat "$run/inputs/secure-boot") == signed ]]; then
    target+=(app-crypt/sbsigntools sys-kernel/installkernel)
    live+=(sys-fs/cryptsetup)
fi
if [[ $(cat "$run/inputs/nvidia-policy") == private ]]; then
    target+=(=x11-drivers/nvidia-drivers-620.85.02)
fi
# Bootstrap do Rust compilado a partir dos fontes.
target+=(=dev-lang/rust-bin-1.98.1)

opts=(--verbose --autounmask=n --getbinpkg=n --backtrack=100 --jobs=1 --color=n)
enter() {
    local tree=$1
    shift
    bash build/personal-chroot.sh offline "$run/roots/$tree" "$@"
}
source_atoms() {
    awk '/^\[ebuild[[:space:]]/ {sub(/^[^]]*][[:space:]]*/, ""); print $1}' "$1" | sort -u
}
build_sources() {
    local tree=$1 plan=$2
    shift 2
    if [[ -n ${PRATA_APPROVED_PLAN_DIR:-} ]]; then
        local before="$PRATA_APPROVED_PLAN_DIR/plan-$plan.log"
        local current="$run/logs/actual-$plan.log" extra
        [[ -s $before ]]
        if ! enter "$tree" emerge "${opts[@]}" --pretend "$@" > "$current" 2>&1; then
            cat "$current" >&2
            exit 1
        fi
        extra=$(comm -13 <(source_atoms "$before") <(source_atoms "$current"))
        if [[ -n $extra ]]; then
            printf 'Operações via ebuild fora do plano aprovado (%s):\n%s\n' "$plan" "$extra" >&2
            exit 1
        fi
    fi
    bash build/personal-chroot.sh online "$run/roots/$tree" \
        emerge "${opts[@]}" --fetchonly "$@"
    enter "$tree" emerge "${opts[@]}" "$@"
}

target_bin=(--usepkg=n)
live_bin=(--usepkg=n)
recovery_bin=(--usepkg=n)
for tree in target live recovery; do
    case "$tree" in
        target) seed=${SB_REUSE_CANDIDATE:-} ;;
        live) seed=${SB_REUSE_LIVE:-} ;;
        recovery) seed=${SB_REUSE_RECOVERY:-} ;;
    esac
    if [[ -n $seed ]]; then
        bash build/reuse-secure-binpkgs.sh "$tree" "$seed"
        bash build/index-personal-binpkgs.sh "$tree"
        declare -n bin_opts="${tree}_bin"
        bin_opts=(--usepkg=y --binpkg-respect-use=y --binpkg-changed-deps=y)
        unset -n bin_opts
    fi
done
# Run against the same roots, flags and authenticated cache as the real merge.
# These logs are deliberately separate from the already installed source RUN.
if [[ ${1:-} == --plan-only ]]; then
    enter target emerge "${opts[@]}" "${target_bin[@]}" --pretend --oneshot --emptytree \
        sys-devel/binutils sys-devel/gcc sys-libs/glibc > "$run/logs/plan-target-toolchain.log" 2>&1 ||
        { cat "$run/logs/plan-target-toolchain.log"; exit 1; }
    if [[ " ${target_bin[*]} " == *" --usepkg=y "* ]] &&
        ! grep -q '^\[binary[[:space:]]' "$run/logs/plan-target-toolchain.log"; then
        echo 'Portage selecionou zero binários na toolchain. Confira o plano e o índice do target.' >&2
        exit 1
    fi
fi
for tree in target live recovery; do
    declare -n atoms="$tree" bin_opts="${tree}_bin"
    if [[ ${1:-} == --plan-only ]]; then
        plan="$run/logs/plan-$tree.log"
        enter "$tree" emerge "${opts[@]}" "${bin_opts[@]}" --pretend --emptytree @world "${atoms[@]}" > "$plan" 2>&1 ||
            { cat "$plan"; exit 1; }
        printf '%s\n' "$tree"
        if [[ " ${bin_opts[*]} " == *" --usepkg=y "* ]] &&
            ! grep -q '^\[binary[[:space:]]' "$plan"; then
            printf 'Portage selecionou zero binários em %s. Confira %s e o índice.\n' "$tree" "$plan" >&2
            exit 1
        fi
        awk '
            /^\[binary[[:space:]]/ { binary++ }
            /^\[ebuild[[:space:]]/ { source++ }
            END { printf "  %d binários, %d operações via ebuild\n", binary, source }
        ' "$plan"
    else
        enter "$tree" emerge "${opts[@]}" "${bin_opts[@]}" --pretend --update --deep --newuse @world "${atoms[@]}"
    fi
    unset -n atoms bin_opts
done
if [[ ${1:-} == --plan-only ]]; then exit 0; fi

build_sources target target-toolchain "${target_bin[@]}" --oneshot --emptytree sys-devel/binutils sys-devel/gcc sys-libs/glibc
enter target /bin/bash -c '
    set -euo pipefail
    tuple=$(gcc -dumpmachine)
    gcc-config -l
    gcc-config "$(gcc-config -l | awk -v tuple="$tuple-" "\$2 ~ \"^\" tuple {latest=\$2} END{print latest}")"
    source /etc/profile
    printf "int main(void) { return 0; }\n" >/tmp/prata-toolchain.c
    for abi in 32 64; do
        gcc -m"$abi" -march=znver3 -O2 /tmp/prata-toolchain.c -o /tmp/prata-toolchain
        /tmp/prata-toolchain
    done
    gcc --version
    ld --version
'
enter target emerge "${opts[@]}" "${target_bin[@]}" --emptytree --pretend @world "${target[@]}"
build_sources target target "${target_bin[@]}" --emptytree @world "${target[@]}"
enter target /bin/bash -c '
    set -eo pipefail
    # personal-chroot starts with a clean PATH. Gentoo exports LLVM paths here.
    source /etc/profile
    set -u
    clang --version
    clang -march=znver3 /tmp/prata-toolchain.c -o /tmp/prata-toolchain
    /tmp/prata-toolchain
    rustc --version
    rustc --print target-cpus | grep -w znver3
'
enter target emerge --pretend --depclean
build_sources live live "${live_bin[@]}" --emptytree @world "${live[@]}"
build_sources recovery recovery "${recovery_bin[@]}" --emptytree @world "${recovery[@]}"
# Pin Replay to the binary instances proven by the installed Target VDB.
# Initialize any profile moves against an empty disposable cache first.
enter replay bash -euo pipefail -c '
    export PKGDIR
    PKGDIR=$(mktemp -d /run/prata-replay-moves.XXXXXXXX)
    emerge --pretend --oneshot --nodeps --usepkg=n --getbinpkg=n --jobs=1 --color=n sys-apps/portage
' > "$run/logs/replay-package-moves.log" 2>&1
manifest=$run/output/replay-binpkgs.tsv
enter target python3 -c "$(cat build/replay-binpkgs.py)" > "$manifest" 2> "$run/logs/replay-selection.log" ||
    { cat "$run/logs/replay-selection.log" >&2; exit 1; }
replay_cache=/var/cache/prata-replay-binpkgs
cache_root=$run/roots/replay$replay_cache
mkdir "$cache_root"
while IFS=$'\t' read -r digest path cpv; do
    [[ $digest =~ ^[[:xdigit:]]{64}$ && $path =~ ^[[:alnum:]_.+/-]+\.gpkg\.tar$ &&
        $path != /* && $path != ../* && $path != */../* ]]
    install -d "$cache_root/${path%/*}"
    cp --reflink=auto -- "$run/roots/target/var/cache/binpkgs/$path" "$cache_root/$path"
done < "$manifest"
check_replay_cache() {
    (cd "$cache_root"; awk -F '\t' '{print $1 "  " $2}' "$manifest" | sha256sum --strict --quiet -c -)
}
check_replay_cache
enter replay env PKGDIR="$replay_cache" emaint --fix binhost > "$run/logs/index-replay.log" 2>&1 ||
    { cat "$run/logs/index-replay.log" >&2; exit 1; }
awk -F '\t' '{print $3}' "$manifest" > "$run/replay-input.cpvs"
mapfile -t replay_cpvs < "$run/replay-input.cpvs"
[[ ${#replay_cpvs[@]} -gt 0 &&
    $(awk '$1=="PACKAGES:" {print $2; exit}' "$cache_root/Packages") == "${#replay_cpvs[@]}" ]]
replay_opts=(--ignore-default-opts --usepkgonly --binpkg-respect-use=y --binpkg-changed-deps=y --emptytree --oneshot --with-bdeps=n)
bash build/replay-use.sh "$run/roots/target/var/db/pkg" > "$run/roots/replay/etc/portage/package.use/zz-prata-replay-target"
enter replay env PKGDIR="$replay_cache" emerge "${opts[@]}" "${replay_opts[@]}" --pretend \
    "${replay_cpvs[@]/#/=}" > "$run/logs/plan-replay-exact.log" 2>&1 ||
    { cat "$run/logs/plan-replay-exact.log" >&2; exit 1; }
check_replay_cache
enter replay env PKGDIR="$replay_cache" emerge "${opts[@]}" "${replay_opts[@]}" \
    "${replay_cpvs[@]/#/=}"
check_replay_cache

cp -a "$run/roots/target/var/lib/portage/world" \
    "$run/roots/replay/var/lib/portage/world"

for tree in target replay; do
    (cd "$run/roots/$tree/var/db/pkg"; find . -name SLOT -printf '%h\n' | sort) > "$run/$tree.cpvs"
done
diff -u "$run/target.cpvs" "$run/replay.cpvs"
for tree in target replay live recovery; do
    (
        cd "$run/roots/$tree/var/db/pkg"
        while IFS= read -r -d '' slot; do
            pkg=${slot%/SLOT}
            printf '%s\t%s\t%s\t%s\n' "${pkg#./}" "$(cat "$slot")" \
                "$(tr -s '[:space:]' '\n' < "$pkg/USE" | awk 'NF' | sort -u | paste -sd' ')" \
                "$(if [[ -r $pkg/ABI_X86 ]]; then tr -s '[:space:]' '\n' < "$pkg/ABI_X86" | awk 'NF' | sort -u | paste -sd' '; fi)"
        done < <(find . -name SLOT -print0 | sort -z)
    ) > "$run/output/$tree-packages.tsv"
done
diff -u "$run/output/target-packages.tsv" "$run/output/replay-packages.tsv"
