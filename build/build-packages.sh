#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make packages}"
reader() { awk '{sub(/\r$/, "")} NF && $1 !~ /^#/ && !seen[$1]++ {print $1}' "$@"; }
# The historical RC1 keeps GNOME Software and its binary Firefox.
mapfile -t target < <(reader packages/base.txt packages/gnome.txt packages/gnome-physical.txt |
    grep -vxE 'gnome-extra/gnome-software|www-client/firefox-bin')
mapfile -t live < <(reader packages/base.txt packages/gnome.txt packages/gnome-live.txt |
    grep -vx 'gnome-extra/gnome-software')
live+=(dev-qt/qttranslations:6 app-dicts/myspell-pt-br)
mapfile -t recovery < <(reader packages/gnome-recovery.txt)
if [[ $(cat "$run/inputs/nvidia-policy") == private ]]; then
    target+=(=x11-drivers/nvidia-drivers-595.112.07-r2)
fi
opts=(--verbose --autounmask=n --getbinpkg=n --backtrack=100 --jobs=1 --color=n)
enter() {
    local tree=$1
    shift
    bash build/personal-chroot.sh online "$run/roots/$tree" "$@"
}
for tree in target live recovery; do
    declare -n atoms="$tree"
    enter "$tree" emerge "${opts[@]}" --pretend --update --deep --newuse @world "${atoms[@]}"
done
unset -n atoms

enter target emerge "${opts[@]}" --usepkg=n --oneshot --emptytree sys-devel/binutils sys-devel/gcc sys-libs/glibc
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
enter target emerge "${opts[@]}" --usepkg=n --emptytree --pretend @world "${target[@]}"
enter target emerge "${opts[@]}" --usepkg=n --emptytree @world "${target[@]}"
enter target /bin/bash -c '
    set -euo pipefail
    clang --version
    clang -march=znver3 /tmp/prata-toolchain.c -o /tmp/prata-toolchain
    /tmp/prata-toolchain
    rustc --version
    rustc --print target-cpus | grep -w znver3
'
enter target emerge --pretend --depclean
# Rebuild the complete Live and recovery dependency trees from this run's sources.
enter live emerge "${opts[@]}" --usepkg=n --emptytree @world "${live[@]}"
enter recovery emerge "${opts[@]}" --usepkg=n --emptytree @world "${recovery[@]}"
mkdir -p "$run/roots/replay/var/cache/binpkgs"
cp -a --reflink=auto "$run/roots/target/var/cache/binpkgs/." "$run/roots/replay/var/cache/binpkgs/"
bash build/personal-chroot.sh offline "$run/roots/replay" emerge "${opts[@]}" \
    --usepkgonly --emptytree @world "${target[@]}"
for tree in target replay; do
    (cd "$run/roots/$tree/var/db/pkg"; find . -name SLOT -printf '%h\n' | sort) > "$run/$tree.cpvs"
done
diff -u "$run/target.cpvs" "$run/replay.cpvs"
for tree in target live recovery; do
    (
        cd "$run/roots/$tree/var/db/pkg"
        while IFS= read -r -d '' slot; do
            pkg=${slot%/SLOT}
            printf '%s\t%s\t%s\t%s\n' "${pkg#./}" "$(cat "$slot")" \
                "$(cat "$pkg/USE")" "$(cat "$pkg/ABI_X86" 2>/dev/null || true)"
        done < <(find . -name SLOT -print0 | sort -z)
    ) > "$run/output/$tree-packages.tsv"
done
