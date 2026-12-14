#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make packages ou make plan-packages}"
source build/phase-checkpoint.sh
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
if [[ -f $run/inputs/extra-target-atoms ]]; then
    mapfile -t extra_target < "$run/inputs/extra-target-atoms"
    target+=("${extra_target[@]}")
fi
target_world=()
toolchain=(sys-devel/binutils sys-devel/gcc sys-libs/glibc)
mode=$(cat "$run/inputs/secure-boot")
if [[ $mode == uefi ]]; then
    for tree in target live recovery; do
        locked_atoms=$(python3 build/live-package-lock.py atoms "$tree")
        mapfile -t "$tree" <<< "$locked_atoms"
    done
    locked_toolchain=$(printf '%s\n' "${target[@]}" | grep -E '^=(sys-devel/(binutils|gcc)|sys-libs/glibc)-[0-9]')
    mapfile -t toolchain <<< "$locked_toolchain"
    target_world=(--oneshot)
fi
if [[ -f $run/inputs/reference-target-packages.tsv ]]; then
    # Preserve inherited packages from the reference inventory without
    # promoting every CPV into the user's world file.
    reference_atoms=$(awk -F '\t' '
        $1 !~ /^[[:alnum:]_+-]+\/[[:alnum:]_.+-]+-[0-9][[:alnum:]_.+-]*$/ {exit 1}
        {print "=" $1}' "$run/inputs/reference-target-packages.tsv")
    [[ -n $reference_atoms && -s $run/inputs/reference-world ]]
    mapfile -t closure <<< "$reference_atoms"
    target+=("${closure[@]}")
    target_world=(--oneshot)
fi

opts=(--ignore-default-opts --verbose --autounmask=n --getbinpkg=n --backtrack=100 --jobs=1 --color=n)
enter() {
    local tree=$1
    shift
    bash build/personal-chroot.sh offline "$run/roots/$tree" env LC_ALL=C.UTF-8 "$@"
}
lang_ready() {
    local root=$run/roots/$1 result
    if result=$(bash build/personal-chroot.sh offline "$root" env LC_ALL=C.UTF-8 locale charmap 2>&1) &&
        [[ $result == UTF-8 ]]; then
        return 0
    fi
    printf 'Preparando C.UTF-8 no ambiente Portage de %s\n' "$1"
    bash build/personal-chroot.sh offline "$root" bash -s < build/stage4-localedef.sh
}
check_seed() {
    local tree=$1 manifest=$run/output/reused-$1-binpkgs.txt signed=$run/output/reused-$1-source.sha256
    [[ -f $manifest ]] || return 0
    gpgv --keyring "$run/inputs/release.gpg" "$signed.sig" "$signed" 2> "$run/logs/seed-$tree-gpg.log"
    (cd "$run/roots/$tree/var/cache/binpkgs"
        awk '$2 ~ /^\.\/binpkgs\/[[:alnum:]_.+/-]+\.gpkg\.tar$/ {
            sub("^./binpkgs/", "", $2); print $1 "  " $2
        }' "$signed" | cmp - "$manifest"
        sha256sum --strict --quiet -c "$manifest")
}
if [[ ${1:-} != --plan-only && -f $run/plan-packages.ok ]]; then
    (cd "$run/logs"; sha256sum --strict -c approved-plan.sha256)
    PRATA_APPROVED_PLAN_DIR=$run/logs
elif [[ ${1:-} != --plan-only && ( -n ${SB_REUSE_CANDIDATE:-}${SB_REUSE_LIVE:-}${SB_REUSE_RECOVERY:-} ||
    -f $run/inputs/reference-target-packages.tsv || $mode == uefi ) ]]; then
    echo 'Reuso ou reconstrução com referência exige make plan-packages no mesmo RUN antes do merge.' >&2
    exit 1
fi
source_atoms() {
    awk '/^\[ebuild[[:space:]]/ {sub(/^[^]]*][[:space:]]*/, ""); print $1}' "$1" | sort -u
}
build_sources() {
    local tree=$1 plan=$2
    shift 2
    lang_ready "$tree"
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
    if [[ $(cat "$run/inputs/network-policy") == offline ]]; then
        enter "$tree" emerge "${opts[@]}" --fetchonly "$@"
    else
        bash build/personal-chroot.sh online "$run/roots/$tree" env LC_ALL=C.UTF-8 emerge "${opts[@]}" --fetchonly "$@"
    fi
    check_seed "$tree"
    enter "$tree" emerge "${opts[@]}" "$@"
    check_seed "$tree"
}

target_bin=(--usepkg=n)
live_bin=(--usepkg=n)
recovery_bin=(--usepkg=n)
for tree in target live recovery; do
    lang_ready "$tree"
    case "$tree" in
        target) seed=${SB_REUSE_CANDIDATE:-} ;;
        live) seed=${SB_REUSE_LIVE:-} ;;
        recovery) seed=${SB_REUSE_RECOVERY:-} ;;
    esac
    if [[ -n $seed ]]; then
        [[ -d $run/inputs/binpkg-trust ]] || { echo 'Informe PRATA_BINPKG_TRUST no preflight.' >&2; exit 1; }
        if [[ ${1:-} == --plan-only ]]; then
            bash build/check-binpkg-inputs.sh "$tree" > "$run/logs/binpkg-trust-$tree.log" 2>&1
            bash build/reuse-secure-binpkgs.sh "$tree" "$seed"
            bash build/index-personal-binpkgs.sh "$tree"
        fi
    fi
    if [[ -f $run/output/reused-$tree-binpkgs.txt ]]; then
        check_seed "$tree"
        declare -n bin_opts="${tree}_bin"
        bin_opts=(--usepkg=y --binpkg-respect-use=y --binpkg-changed-deps=y)
        unset -n bin_opts
    elif [[ -n $seed ]]; then
        echo "Não houve importação autenticada de $tree no plano." >&2
        exit 1
    fi
done
# Run against the same roots, flags and authenticated cache as the real merge.
# These logs are deliberately separate from the already installed source RUN.
if [[ ${1:-} == --plan-only ]]; then
    enter target emerge "${opts[@]}" "${target_bin[@]}" --pretend --oneshot --emptytree \
        "${toolchain[@]}" > "$run/logs/plan-target-toolchain.log" 2>&1 ||
        { cat "$run/logs/plan-target-toolchain.log"; exit 1; }
    if [[ " ${target_bin[*]} " == *" --usepkg=y "* ]] &&
        ! grep -q '^\[binary[[:space:]]' "$run/logs/plan-target-toolchain.log"; then
        echo 'Portage selecionou zero binários na toolchain. Confira o plano e o índice do target.' >&2
        exit 1
    fi
fi
for tree in target live recovery; do
    declare -n atoms="$tree" bin_opts="${tree}_bin"
    world_opts=()
    [[ $tree != target ]] || world_opts=("${target_world[@]}")
    if [[ ${1:-} == --plan-only ]]; then
        plan="$run/logs/plan-$tree.log"
        enter "$tree" emerge "${opts[@]}" "${bin_opts[@]}" "${world_opts[@]}" --pretend --emptytree @world "${atoms[@]}" > "$plan" 2>&1 ||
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
if [[ ${1:-} == --plan-only ]]; then
    (cd "$run/logs"; sha256sum plan-{target-toolchain,target,live,recovery}.log > approved-plan.sha256)
    exit 0
fi

prata_checkpoint_merge packages-toolchain target build_sources target target-toolchain "${target_bin[@]}" --oneshot --emptytree "${toolchain[@]}"
lang_ready target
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
build_target() {
    build_sources target target "${target_bin[@]}" "${target_world[@]}" --emptytree @world "${target[@]}"
    if [[ $mode == uefi ]]; then
        install -m644 manifests/live-uefi-20261213/target.world "$run/roots/target/var/lib/portage/world"
    elif [[ -f $run/inputs/reference-world ]]; then
        install -m644 "$run/inputs/reference-world" "$run/roots/target/var/lib/portage/world"
    fi
}
prata_checkpoint_merge packages-target target build_target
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
prata_checkpoint_merge packages-live live build_sources live live "${live_bin[@]}" --emptytree @world "${live[@]}"
prata_checkpoint_merge packages-recovery recovery build_sources recovery recovery "${recovery_bin[@]}" --emptytree @world "${recovery[@]}"
replay_packages() {
    # Pin Replay to the binary instances proven by the installed Target VDB.
    # Initialize any profile moves against an empty disposable cache first.
    lang_ready replay
    if [[ -d $run/inputs/binpkg-trust ]]; then
        bash build/check-binpkg-inputs.sh replay > "$run/logs/replay-package-moves.log" 2>&1
    else
        enter replay bash -euo pipefail -c '
            export PKGDIR
            PKGDIR=$(mktemp -d /run/prata-replay-moves.XXXXXXXX)
            emerge --pretend --oneshot --nodeps --usepkg=n --getbinpkg=n --jobs=1 --color=n sys-apps/portage
        ' > "$run/logs/replay-package-moves.log" 2>&1
    fi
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
}
prata_checkpoint_merge packages-replay replay replay_packages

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
for tree in target replay live recovery; do
    if [[ $mode == uefi ]]; then
        locked_tree=$tree
        if [[ $tree == replay ]]; then locked_tree=target; fi
        python3 build/live-package-lock.py verify "$locked_tree" "$run/roots/$tree"
    fi
    if [[ -f $run/inputs/reference-$tree-packages.tsv ]]; then
        diff -u "$run/inputs/reference-$tree-packages.tsv" "$run/output/$tree-packages.tsv"
    fi
done
for tree in target replay; do
    python3 build/package-identity.py "$run/roots/$tree/var/db/pkg" > "$run/output/$tree-identity.tsv"
done
diff -u "$run/output/target-identity.tsv" "$run/output/replay-identity.tsv"
