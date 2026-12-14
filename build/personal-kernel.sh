#!/usr/bin/env bash
set -euo pipefail
: "${run:?Execute make kernel}"
inputs=$run/inputs
target=$run/roots/target
work=$run/kernel
mkdir -p "$work"
secure=$(cat "$inputs/secure-boot")
variants=(k0 k2)
k0=6.18.65-gentoo-dist-bin
if [[ $secure == uefi ]]; then
    variants=()
    if [[ ! -d $work/k0 ]]; then
        extract=$(mktemp -d "$work/k0-extract.XXXXXXXX")
        install -Dm644 "$inputs/k0-vmlinuz" "$extract/boot/vmlinuz"
        install -m644 "$inputs/k0-config" "$extract/config"
        mkdir -p "$extract/usr/lib/modules"
        tar --zstd -xf "$inputs/k0-modules.tar.zst" -C "$extract/usr/lib/modules"
        rm -f -- "$extract/usr/lib/modules/$k0/"{source,build}
        mv -T -- "$extract" "$work/k0"
    fi
else
    k0=''
fi
for variant in "${variants[@]}"; do
    if [[ ! -d $work/$variant ]]; then
        extract=$(mktemp -d "$work/$variant-extract.XXXXXXXX")
        tar --zstd -xf "$inputs/$variant.tar.zst" -C "$extract"
        (cd "$extract"; sha256sum --strict -c SHA256SUMS)
        mv -T -- "$extract" "$work/$variant"
    fi
    (cd "$work/$variant"; sha256sum --strict -c SHA256SUMS)
done
if [[ $secure != uefi ]]; then k0=$(sed -n 's/^release=//p' "$work/k0/manifest"); fi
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
mkdir -p "$obj"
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
        if [[ ! -d $work/source ]]; then
            source_stage=$(mktemp -d "$work/source-patch.XXXXXXXX")
            cp -a --reflink=auto "$src/." "$source_stage/"
            patch --batch --forward --fuzz=0 -d "$source_stage" -p1 < patches/kernel/x86-znver3-7.3.patch
            mv -T -- "$source_stage" "$work/source"
        fi
        src=$work/source
        kbuild[2]="$src"
        selection=patched
    fi
fi
if [[ $secure == uefi ]]; then
    # The recorded Kconfig already includes the effects of the historical fragments.
    fragments=()
fi
cat > "$work/version.config" <<CONF
CONFIG_LOCALVERSION="-prata-k3-$suffix"
CONFIG_LOCALVERSION_AUTO=n
CONF
fragments+=("$work/version.config")
if [[ $secure != off ]]; then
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
    if [[ $secure == signed ]]; then fragments+=(config/kernel/personal-secure-boot.config); fi
    fragments+=("$work/trust.config")
fi
if [[ $secure == uefi ]]; then
    [[ $experiment == baseline ]]
    install -m644 "$inputs/k3.config" "$work/k3-base.config"
else
    bash build/k3-kconfig-base.sh "$work/k2/config" > "$work/k3-base.config"
fi
if [[ -f $work/kbuild.sha256 ]]; then
    sha256sum --strict -c "$work/kbuild.sha256"
    read -r release < "$work/k3.release"
else
    KCONFIG_CONFIG="$obj/.config" "$src/scripts/kconfig/merge_config.sh" -m -O "$obj" \
        "$work/k3-base.config" "${fragments[@]}"
    "${kbuild[@]}" olddefconfig
    bash build/check-kconfig.sh "$obj/.config" "${fragments[@]}" | tee "$work/unresolved"
    if [[ $secure != uefi ]] && grep -Fxq 'CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC=y' "$work/k2/config"; then
        grep -Fxq 'CONFIG_BOOTPARAM_SOFTLOCKUP_PANIC=1' "$obj/.config" || {
            echo 'O K3 perdeu a política de panic por soft lockup do K2.' >&2
            exit 1
        }
    fi
    [[ $(sed -n 's/^CONFIG_NR_CPUS=//p' "$obj/.config") -ge 16 ]]
    for variant in k0 "${variants[@]:1}"; do
        "$src/scripts/diffconfig" "$work/$variant/config" "$obj/.config" > "$run/output/$variant-to-k3.diff"
    done
    "${kbuild[@]}" prepare
    release=$("${kbuild[@]}" -s kernelrelease)
    [[ $release == 7.3.7-gentoo-prata-k3-"$suffix" ]]
    printf '%s\n' "$release" > "$work/k3.release"
    kbuild_log=$(mktemp "$run/logs/kbuild.XXXXXXXX")
    "${kbuild[@]}" -j14 V=1 bzImage modules > "$kbuild_log" 2>&1 || {
        tail -60 "$kbuild_log"
        exit 1
    }
    cp "$kbuild_log" "$run/logs/kbuild.log"
    if [[ $experiment != generic ]]; then
        grep -m1 -E -- ' -march=znver3([[:space:]]|$)' "$run/logs/"kbuild.* > "$work/zen3-kbuild-evidence.log"
    fi
    sha256sum -- "$obj/.config" "$obj/arch/x86/boot/bzImage" "$obj/vmlinux" "$obj/System.map" \
        "$obj/Module.symvers" "$work/k3.release" "$run/logs/kbuild.log" > "$work/kbuild.sha256.tmp"
    mv -T -- "$work/kbuild.sha256.tmp" "$work/kbuild.sha256"
fi
[[ $release == 7.3.7-gentoo-prata-k3-"$suffix" ]]
if [[ $secure != off ]]; then
    openssl x509 -in "$inputs/sb-module.pem" -outform DER | cmp - "$obj/certs/x509_certificate_list"
fi

if [[ -f $work/payload.sha256 ]]; then
    payload=$work/payload
    (cd "$payload"; sha256sum --strict --quiet -c "$work/payload.sha256")
    module_dir=$payload/usr/lib/modules/$release
else
    payload=$(mktemp -d "$work/payload-attempt.XXXXXXXX")
    mkdir -p "$payload/usr" "$payload/boot"
    "${kbuild[@]}" INSTALL_MOD_PATH="$payload/usr" INSTALL_MOD_STRIP=1 modules_install
    module_dir="$payload/usr/lib/modules/$release"
    rm -f -- "$module_dir"/{build,source}
    install -m644 "$obj/arch/x86/boot/bzImage" "$payload/boot/vmlinuz-$release"
    install -m644 "$obj/.config" "$payload/boot/config-$release"
    if [[ $(cat "$inputs/nvidia-policy") == private ]]; then
        source build/personal-nvidia.sh
        version=620.85.02
        dist="$target/var/cache/distfiles/NVIDIA-kernel-module-source-$version.tar.xz"
        if [[ ! -f $dist ]]; then
            read -r network < "$inputs/network-policy"
            [[ $network != fetch ]] || network=online
            bash build/personal-chroot.sh "$network" "$target" \
                emerge --jobs=1 --getbinpkg=n --fetchonly "=x11-drivers/nvidia-drivers-$version"
        fi
        manifest="$inputs/gentoo/x11-drivers/nvidia-drivers/Manifest"
        hash=$(awk -v input="${dist##*/}" '$1=="DIST" && $2==input {for(i=4;i<NF;i+=2) if($i=="SHA512") print $(i+1)}' "$manifest")
        [[ $hash =~ ^[[:xdigit:]]{128}$ ]]
        printf '%s  %s\n' "$hash" "$dist" | sha512sum --strict -c -
        if [[ ! -f $work/nvidia.sha256 ]]; then
            nvidia_dir=$(mktemp -d "$work/nvidia-build.XXXXXXXX")
            nvidia_log=$(mktemp "$run/logs/nvidia-build.XXXXXXXX")
            tar -xJf "$dist" --strip-components=1 -C "$nvidia_dir"
            prata_build_nvidia_modules "$nvidia_dir" "$src" "$obj" "$nvidia_log"
            printf '%s\n' "$nvidia_dir" > "$work/nvidia-source"
            printf '%s\n' "$nvidia_log" > "$work/nvidia-log"
            for name in "${prata_nvidia_modules[@]}"; do
                sha256sum -- "$nvidia_dir/kernel-open/$name.ko"
            done > "$work/nvidia.sha256.tmp"
            sha256sum -- "$nvidia_log" "$work/nvidia-source" "$work/nvidia-log" >> "$work/nvidia.sha256.tmp"
            mv -T -- "$work/nvidia.sha256.tmp" "$work/nvidia.sha256"
        fi
        sha256sum --strict --quiet -c "$work/nvidia.sha256"
        read -r nvidia_dir < "$work/nvidia-source"
        read -r nvidia_log < "$work/nvidia-log"
        awk '/.naked. return found/ { ++count } END { print count + 0 }' "$nvidia_log" > "$work/nvidia-rethunk.count"
        sha256sum --strict --quiet -c "$work/kbuild.sha256"
        reference=$(find "$module_dir/kernel" -type f -name '*.ko*' -print -quit)
        vermagic=$(modinfo -F vermagic "$reference")
        [[ $vermagic == "$release "* ]]
        for name in "${prata_nvidia_modules[@]}"; do
            module="$nvidia_dir/kernel-open/$name.ko"
            prata_check_nvidia_module "$module" "$version" "$vermagic" "$obj/vmlinux"
            install -Dm644 "$module" "$module_dir/updates/nvidia/$name.ko"
        done
    fi
    if [[ $secure != off ]]; then
        module_key=$(private_key "${SB_MODULE_KEY:?Informe SB_MODULE_KEY}" "$base")
        [[ $module_key != "$project/"* ]] || die "Chave dentro do checkout."
        rm -f -- "$obj/certs/signing_key.pem"
        python3 boot/module-sign.py "$module_dir" "$inputs/sb-module.pem" \
            --key "$module_key" --sign-file "$obj/scripts/sign-file"
    fi
    depmod -b "$payload/usr" -e -F "$obj/System.map" "$release" 2> "$work/depmod.log"
    [[ ! -s $work/depmod.log ]] || { cat "$work/depmod.log"; exit 1; }
    depmod -n -b "$payload/usr" -e -E "$obj/Module.symvers" "$release" > /dev/null 2> "$work/depmod-crc.log"
    [[ ! -s $work/depmod-crc.log ]] || { cat "$work/depmod-crc.log"; exit 1; }
    if [[ $(cat "$inputs/nvidia-policy") == private ]]; then
        for name in "${prata_nvidia_modules[@]}"; do
            modprobe -C /dev/null -d "$payload/usr" -S "$release" --show-depends "${name//-/_}" > "$work/$name-depends.log"
            grep -Fq "/updates/nvidia/$name.ko" "$work/$name-depends.log"
        done
    fi
    (cd "$payload"; find . -type f -print0 | sort -z | xargs -0 sha256sum > "$work/payload.sha256.tmp")
    if [[ -e $work/payload ]]; then
        retained=$(mktemp -d "$work/unconfirmed-payload.XXXXXXXX")
        mv -T -- "$work/payload" "$retained/payload"
    fi
    mv -T -- "$payload" "$work/payload"
    mv -T -- "$work/payload.sha256.tmp" "$work/payload.sha256"
    payload=$work/payload
    module_dir=$payload/usr/lib/modules/$release
fi
published=$target/usr/lib/modules/$release
if [[ ! -e $published ]]; then
    stage=$(mktemp -d "$target/usr/lib/modules/.prata-k3.XXXXXXXX")
    cp -a --reflink=auto "$module_dir" "$stage/"
    mv -T -- "$stage/$release" "$published"
    rmdir -- "$stage"
fi
diff -qr --no-dereference -- "$module_dir" "$published"
cp -a "$payload/boot/." "$target/boot/"
for file in "vmlinuz-$release" "config-$release"; do
    cmp "$payload/boot/$file" "$target/boot/$file"
done
printf 'kernelrelease=%s\nconfig=%s\ncpu=%s\nnvidia=%s\n' "$release" "$experiment" "$selection" \
    "$(cat "$inputs/nvidia-policy")" > "$run/output/kernel.txt"
install -m644 "$obj/.config" "$run/output/k3.config"
gcc --version | sed -n '1p' >> "$run/output/kernel.txt"
