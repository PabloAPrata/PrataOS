#!/usr/bin/env bash
# Audit the recovered Stage4 without modifying the roots, images or phase markers.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/candidate-common.sh"
[[ ( $# == 1 || $# == 2 ) && $1 == fc47a513f623.RIUBwCTb ]] ||
    fail 'Uso: audit-stage4-boot.sh RUN [TOOLS_ROOT]'
id=$1
check_destination
exec 8<"$destination/build.lock"
flock -sn 8 || fail 'O BUILD_ROOT está em uso.'
run=$destination/runs/$id
out=$run/output
[[ -d $out ]] || out=$destination/candidates/$id
target=$run/roots/target
inputs=$run/inputs
sbverify=$(qa_sbverify "${2:-}")
commit=$(cat "$run/commit")
[[ $commit =~ ^[0-9a-f]{40}$ && $id == "${commit:0:12}".* &&
    $(cat "$inputs/secure-boot") == signed ]]
for marker in packages kernel stage4; do
    file=$run/$marker.ok
    [[ -f $file && ! -L $file && ! -s $file && $(stat -c %u "$file") == 0 ]] ||
        fail "Marcador ausente ou inesperado: $marker.ok"
done
evidence=$(mktemp -d "$run/logs/stage4-boot-audit.XXXXXXXX")
printf 'STAGE4_BOOT_AUDIT=%s\n' "$evidence"
exec > >(tee -a "$evidence/audit.log") 2>&1
stat -c '%n %y' "$run/stage4.ok"
if [[ -f $out/SHA256SUMS.sig ]]; then
    (
        cd "$out"
        gpgv --keyring "$inputs/release.gpg" SHA256SUMS.sig SHA256SUMS
        awk '$2 ~ /^\.\/(target\.squashfs|target\.sha256|k3\.tar\.zst)$/ {
            print; ++n[$2]; ++total
        } END {exit length(n)!=3 || total!=3}' SHA256SUMS | sha256sum --strict -c -
    )
elif [[ -f $out/stage4-recovery.txt ]]; then
    receipt=$out/stage4-recovery.txt
    grep -Fxq "run=$id" "$receipt"
    grep -Fxq "recipe=$commit" "$receipt"
    awk '/^[[:xdigit:]]{64}  / {print}' "$receipt" | sha256sum --strict -c -
fi
(cd "$out"; sha256sum --strict -c target.sha256)
(
    cd "$inputs"
    awk '$2 ~ /^(sb-efi\.pem|sb-refind\.efi|sb-stub\.efi)$/ { print; ++n[$2]; ++total }
        END {exit length(n)!=3 || total!=3}' SHA256SUMS | sha256sum --strict -c -
)
printf 'Chamada ldconfig no Dracut do Target e diretivas include:\n'
grep -nE 'LDCONFIG.*-r|ldconfig exited ungracefully' "$target/usr/bin/dracut"
for file in "$target/etc/ld.so.conf" "$target/etc/ld.so.conf.d/"*.conf; do
    [[ -f $file ]] || continue
    awk '/^[[:space:]]*include[[:space:]]/ {printf "%s:%d:%s\n", FILENAME, FNR, $0}' "$file"
done

scratch=$(mktemp -d "$evidence/scratch.XXXXXXXX")
trap 'rm -r -- "$scratch"' EXIT
skipcpio=/usr/lib/dracut/skipcpio
[[ -x $skipcpio ]] || skipcpio=/usr/lib/dracut/src/skipcpio/skipcpio
[[ -x $skipcpio ]] || fail 'skipcpio do Dracut não encontrado no host.'
bootdir=$target/usr/share/prata/secure-boot
for name in refind k0 k3; do
    image=$bootdir/$name.efi
    "$sbverify" --cert "$inputs/sb-efi.pem" "$image"
    unsquashfs -cat "$out/target.squashfs" "usr/share/prata/secure-boot/$name.efi" |
        cmp - "$image"
    sha256sum -- "$image"
done

audit_initrd() (
    set -euo pipefail
    image=$1 release=$2 label=$3
    tree=$scratch/$label/root
    early=$scratch/$label/early
    mkdir -p -m755 -- "$tree" "$early"
    "$skipcpio" "$image" | zstd -tq -
    (cd "$early"; lsinitrd --unpackearly "$image")
    [[ -s $early/kernel/x86/microcode/AuthenticAMD.bin ]]
    (cd "$tree"; lsinitrd --unpack "$image")
    [[ -e $tree/init || -L $tree/init ]]
    lsinitrd -m "$image" > "$evidence/$label-modules.txt"
    grep -Fxq btrfs "$evidence/$label-modules.txt"
    modules=$tree/usr/lib/modules/$release
    [[ -d $modules ]] || modules=$tree/lib/modules/$release
    [[ -s $modules/modules.dep ]]
    if [[ $label == k3-uki && $(cat "$inputs/nvidia-policy") == private ]]; then
        for name in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
            [[ -n $(find "$modules" -type f -name "$name.ko*" -print -quit) ]] ||
                fail "Módulo esperado ausente do initramfs K3: $name"
        done
    fi
    if [[ $label == *-uki ]]; then
        [[ -x $tree/usr/lib/systemd/system-generators/systemd-gpt-auto-generator ]]
    fi

    if [[ -s $tree/etc/ld.so.cache ]]; then
        ldconfig -p -C "$tree/etc/ld.so.cache" > "$evidence/$label-cache.txt"
        printf '%s: ld.so.cache presente\n' "$label"
    else
        printf '%s: ld.so.cache ausente\n' "$label"
    fi
    if [[ -f $tree/etc/ld.so.conf ]]; then
        cp -- "$tree/etc/ld.so.conf" "$evidence/$label-ld.so.conf"
        if ldconfig -N -X -r "$tree" -f /etc/ld.so.conf \
            > "$evidence/$label-ldconfig-probe.txt" 2>&1; then
            printf '%s: ldconfig -r aceitou a configuração extraída\n' "$label"
        else
            status=$?
            cat "$evidence/$label-ldconfig-probe.txt"
            printf '%s: ldconfig -r retornou %s; conferindo as dependências com o carregador real\n' "$label" "$status"
        fi
    fi
    find "$tree" -type f -perm /111 -print0 > "$scratch/$label/executables"
    count=0
    while IFS= read -r -d '' executable; do
        magic=$(od -An -tx1 -N4 -- "$executable" | tr -d ' \n')
        [[ $magic == 7f454c46 ]] || continue
        interpreter=$(readelf -lW -- "$executable" |
            sed -n 's/.*Requesting program interpreter: \([^]]*\)].*/\1/p')
        [[ -n $interpreter ]] || continue
        [[ $interpreter == /* && $interpreter != *$'\n'* ]]
        path=${executable#"$tree"}
        printf '%s\n' "$path"
        # Invoke only the dynamic loader in list mode, without host env or network.
        result=$(env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C \
            unshare --mount --net --ipc --pid --fork --kill-child --propagation private \
            chroot --userspec=65534:65534 --groups=65534 "$tree" "$interpreter" --list "$path")
        printf '%s\n' "$result"
        [[ $result != *'not found'* ]]
        (( count += 1 ))
    done < "$scratch/$label/executables" > "$evidence/$label-loader.txt" 2>&1
    (( count > 0 ))
    printf '%s: %d executáveis dinâmicos conferidos\n' "$label" "$count"
)

for name in k0 k3; do
    release=$(cat "$run/kernel/$name.release")
    image=$target/boot/initramfs-$release.img
    unsquashfs -cat "$out/target.squashfs" "boot/initramfs-$release.img" | cmp - "$image"
    # Give objcopy a separate output, since an omitted output rewrites its input.
    objcopy --dump-section ".initrd=$scratch/$name.initrd" \
        --dump-section ".linux=$scratch/$name.linux" \
        --dump-section ".uname=$scratch/$name.uname" \
        --dump-section ".cmdline=$scratch/$name.cmdline" \
        "$bootdir/$name.efi" "$scratch/$name.copy.efi"
    cmp "$scratch/$name.linux" "$target/boot/vmlinuz-$release"
    [[ $(tr -d '\000' < "$scratch/$name.uname") == "$release" ]]
    cmdline=$(tr -d '\000' < "$scratch/$name.cmdline")
    [[ " $cmdline " == *' module.sig_enforce=1 '* && " $cmdline " == *' lockdown=integrity '* ]]
    audit_initrd "$image" "$release" "$name-boot"
    audit_initrd "$scratch/$name.initrd" "$release" "$name-uki"
    if [[ $name == k3 ]]; then
        tar --zstd -xOf "$out/k3.tar.zst" "./boot/initramfs-$release.img" | cmp - "$image"
    fi
done
printf 'STAGE4_BOOT_STATIC=OK RUN=%s evidence=%s\n' "$id" "$evidence"
