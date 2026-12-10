#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make kernel}"
inputs=$run/inputs
target=$run/roots/target
work=$run/kernel
mkdir "$work"
for variant in k0 k2; do
    mkdir "$work/$variant"
    tar --zstd -xf "$inputs/$variant.tar.zst" -C "$work/$variant"
    (cd "$work/$variant"; sha256sum --strict -c SHA256SUMS)
done
k0=$(sed -n 's/^release=//p' "$work/k0/manifest")
[[ $k0 == 6.18.65-gentoo-dist-bin ]]
printf '%s\n' "$k0" > "$work/k0.release"
for tree in live target recovery; do
    root="$run/roots/$tree"
    install -d "$root/usr/lib/modules"
    install -Dm644 "$work/k0/boot/vmlinuz" "$root/boot/vmlinuz-$k0"
    install -Dm644 "$work/k0/config" "$root/boot/config-$k0"
    cp -a "$work/k0/usr/lib/modules/$k0" "$root/usr/lib/modules/"
done

src="$target/usr/src/linux-7.3.7-gentoo"
[[ -f $src/Makefile ]]
obj=$work/obj
mkdir "$obj"
experiment=$(cat "$inputs/k3-experiment")
suffix="$experiment-${COMMIT:0:12}-${run##*.}"
kbuild=(make -C "$src" O="$obj" ARCH=x86 CC=gcc KBUILD_BUILD_USER=prata KBUILD_BUILD_HOST=workstation)
fragments=(config/kernel/personal.config)
case "$experiment" in
    hz1000|preempt)
        # Replace the corresponding baseline choice before merging the overlay.
        baseline="$work/personal.config"
        if [[ $experiment == hz1000 ]]; then
            sed '/^CONFIG_HZ_300=/d' "${fragments[0]}" > "$baseline"
        else
            sed '/^CONFIG_PREEMPT_LAZY=/d' "${fragments[0]}" > "$baseline"
        fi
        fragments=("$baseline" "config/kernel/personal-$experiment.config")
        ;;
esac
if [[ $experiment != generic ]]; then
    fragments+=(config/kernel/k3-hardware.config)
fi
selection=generic
if [[ $experiment != generic ]]; then
    if grep -Eq '^[[:space:]]*config[[:space:]]+MZEN3$' "$src/arch/x86/Kconfig.cpu"; then
        selection=native-kconfig
        echo CONFIG_MZEN3=y > "$work/cpu.config"
        fragments+=("$work/cpu.config")
    else
        # Preserve the installed ebuild source for package verification.
        cp -a --reflink=auto "$src" "$work/source"
        src=$work/source
        patch --batch --forward --fuzz=0 -d "$src" -p1 < patches/kernel/x86-znver3-7.3.patch
        kbuild[2]="$src"
        selection=patched
    fi
fi
cat > "$work/version.config" <<CONF
CONFIG_LOCALVERSION="-prata-k3-$suffix"
CONFIG_LOCALVERSION_AUTO=n
CONF
fragments+=("$work/version.config")
secure=$(cat "$inputs/secure-boot")
if [[ $secure == signed ]]; then
    source boot/secure-boot.sh
    for setting in EFI_STUB MODULE_SIG SECURITY_LOCKDOWN_LSM SECURITY_LOCKDOWN_LSM_EARLY; do
        grep -Fxq "CONFIG_$setting=y" "$work/k0/config" || die "K0 incompatível: $setting"
    done
    grep -Eq '^CONFIG_DM_VERITY=[ym]$' "$work/k0/config" || die "K0 sem dm-verity."
    k0_modules="$work/k0/usr/lib/modules/$k0"
    while IFS= read -r -d '' module; do
        [[ $(modinfo -F sig_id "$module") == 'PKCS#7' ]] || die "K0 contém módulo sem assinatura: $module"
    done < <(find "$k0_modules" -type f \
        \( -name '*.ko' -o -name '*.ko.gz' -o -name '*.ko.xz' -o -name '*.ko.zst' \) -print0)
    printf 'CONFIG_SYSTEM_TRUSTED_KEYS="%s"\nCONFIG_MODULE_SIG_KEY="certs/signing_key.pem"\n' \
        "$inputs/sb-module.pem" > "$work/trust.config"
    fragments+=(config/kernel/personal-secure-boot.config "$work/trust.config")
fi
KCONFIG_CONFIG="$obj/.config" "$src/scripts/kconfig/merge_config.sh" -m -O "$obj" \
    "$work/k2/config" "${fragments[@]}"
"${kbuild[@]}" olddefconfig
for fragment in "${fragments[@]}"; do
    while IFS= read -r request; do
        [[ $request == CONFIG_*=* ]] || continue
        if [[ $request == *=n ]]; then
            ! grep -Eq "^${request%=n}=[ym]" "$obj/.config" || echo "$request"
        elif ! grep -Fxq "$request" "$obj/.config"; then
            printf 'solicitado %s, resolvido: ' "$request"
            grep -E "^(# )?${request%%=*}[ =]" "$obj/.config" || echo ausente
        fi
    done < <(sed -E 's/^# (CONFIG_[A-Za-z0-9_]+) is not set$/\1=n/' "$fragment")
done | tee "$work/unresolved"
[[ ! -s $work/unresolved ]]
[[ $(sed -n 's/^CONFIG_NR_CPUS=//p' "$obj/.config") -ge 16 ]]
for variant in k0 k2; do
    "$src/scripts/diffconfig" "$work/$variant/config" "$obj/.config" > "$run/output/$variant-to-k3.diff"
done
"${kbuild[@]}" prepare
release=$("${kbuild[@]}" -s kernelrelease)
[[ $release == 7.3.7-gentoo-prata-k3-"$suffix" ]]
printf '%s\n' "$release" > "$work/k3.release"
"${kbuild[@]}" -j14 V=1 bzImage modules > "$run/logs/kbuild.log" 2>&1 || {
    tail -60 "$run/logs/kbuild.log"; exit 1;
}
if [[ $experiment != generic ]]; then
    grep -m1 -E -- ' -march=znver3([[:space:]]|$)' "$run/logs/kbuild.log"
fi
payload=$work/payload
mkdir -p "$payload/usr" "$payload/boot"
"${kbuild[@]}" INSTALL_MOD_PATH="$payload/usr" INSTALL_MOD_STRIP=1 modules_install
module_dir="$payload/usr/lib/modules/$release"
rm -f -- "$module_dir"/{build,source}
install -m644 "$obj/arch/x86/boot/bzImage" "$payload/boot/vmlinuz-$release"
install -m644 "$obj/.config" "$payload/boot/config-$release"
if [[ $(cat "$inputs/nvidia-policy") == private ]]; then
    version=620.85.02
    dist="$target/var/cache/distfiles/NVIDIA-kernel-module-source-$version.tar.xz"
    bash build/personal-chroot.sh online "$target" emerge --fetchonly "=x11-drivers/nvidia-drivers-$version"
    manifest="$inputs/gentoo/x11-drivers/nvidia-drivers/Manifest"
    hash=$(awk -v input="${dist##*/}" '$1=="DIST" && $2==input {for(i=4;i<NF;i+=2) if($i=="SHA512") print $(i+1)}' "$manifest")
    [[ $hash =~ ^[[:xdigit:]]{128}$ ]]
    printf '%s  %s\n' "$hash" "$dist" | sha512sum --strict -c -
    mkdir "$work/nvidia"
    tar -xJf "$dist" --strip-components=1 -C "$work/nvidia"
    CFLAGS="-g0" CXXFLAGS="-g0" \
    make -C "$work/nvidia" -j14 \\
        ARCH=x86_64 TARGET_ARCH=x86_64 \\
        CC=gcc CXX=g++ LD=ld \\
        SYSSRC="$src" SYSOUT="$obj" NV_VERBOSE=1 modules \\
        > "$run/logs/nvidia-build.log" 2>&1 || {
            tail -60 "$run/logs/nvidia-build.log"
            exit 1
        }
    for name in nvidia nvidia-drm nvidia-modeset nvidia-uvm nvidia-peermem; do
        module="$work/nvidia/kernel-open/$name.ko"
        [[ $(modinfo -F vermagic "$module") == "$release "* ]]
        [[ $(modinfo -F version "$module") == "$version" ]]
        install -Dm644 "$module" "$module_dir/updates/nvidia/$name.ko"
    done
fi
if [[ $secure == signed ]]; then
    module_key=$(private_key "${SB_MODULE_KEY:?Informe SB_MODULE_KEY}" "$base")
    [[ $module_key != "$project/"* ]] || die "Chave dentro do checkout."
    rm -f -- "$obj/certs/signing_key.pem"
    python3 boot/module-sign.py "$module_dir" "$inputs/sb-module.pem" \
        --key "$module_key" --sign-file "$obj/scripts/sign-file"
fi
depmod -b "$payload/usr" -e -F "$obj/System.map" "$release" 2> "$work/depmod.log"
[[ ! -s $work/depmod.log ]] || { cat "$work/depmod.log"; exit 1; }
cp -a "$module_dir" "$target/usr/lib/modules/"
cp -a "$payload/boot/." "$target/boot/"
printf 'kernelrelease=%s\nconfig=%s\ncpu=%s\nnvidia=%s\n' "$release" "$experiment" "$selection" \
    "$(cat "$inputs/nvidia-policy")" > "$run/output/kernel.txt"
install -m644 "$obj/.config" "$run/output/k3.config"
gcc --version | sed -n '1p' >> "$run/output/kernel.txt"
