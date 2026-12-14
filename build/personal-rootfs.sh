#!/usr/bin/env bash
set -euo pipefail
profile=default/linux/amd64/23.0/desktop/gnome/systemd
inputs=${run:?}/inputs
mode=$(cat "$inputs/secure-boot")
(cd "$inputs"; sha256sum --strict -c SHA256SUMS)
(cd "$inputs/gentoo"; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) |
    sha256sum | cmp - "$inputs/repository.sha256"
if [[ -d $inputs/distfiles ]]; then
    gpgv --keyring "$inputs/release.gpg" "$inputs/distfiles.sha256.sig" "$inputs/distfiles.sha256"
    (cd "$inputs/distfiles"; sha256sum --strict --quiet -c ../distfiles.sha256)
fi
awk -v profile="$profile" '$1=="amd64" && $2==profile && $3=="stable" {found=1} END{exit !found}' "$inputs/gentoo/profiles/profiles.desc"
mkdir "$run/roots"
for tree in target live replay recovery; do
    root="$run/roots/$tree"
    mkdir "$root"
    tar --numeric-owner --xattrs --xattrs-include='*' -xpf "$inputs/stage3" -C "$root"
    if [[ $tree != replay && -d $inputs/distfiles ]]; then
        install -d "$root/var/cache/distfiles"
        cp --reflink=auto -- "$inputs/distfiles/."/* "$root/var/cache/distfiles/"
    fi
    mkdir -p "$root/var/db/repos/gentoo"
    cp -a --reflink=auto "$inputs/gentoo/." "$root/var/db/repos/gentoo/"
    ln -sfn "/var/db/repos/gentoo/profiles/$profile" "$root/etc/portage/make.profile"
    rm -f "$root/etc/resolv.conf"
    install -m 644 /etc/resolv.conf "$root/etc/resolv.conf"
    for name in package.use package.env package.license package.accept_keywords repos.conf; do
        mkdir -p "$root/etc/portage/$name"
    done
    printf '[DEFAULT]\nmain-repo = gentoo\n[gentoo]\nlocation = /var/db/repos/gentoo\nauto-sync = no\n' > "$root/etc/portage/repos.conf/prata.conf"
    install -m644 config/portage/package.use/base "$root/etc/portage/package.use/prata-base"
    if [[ $tree == live ]]; then
        printf 'sys-fs/squashfs-tools zstd\n' > "$root/etc/portage/package.use/prata-live"
    fi
    if [[ $tree == target || $tree == replay || $tree == live ]]; then
        cp -a overlays/prata-desktop "$root/var/db/repos/"
        chmod -R a+rX,go-w -- "$root/var/db/repos/prata-desktop"
        install -m644 config/portage/prata-desktop.conf "$root/etc/portage/repos.conf/"
    fi
    case "$tree" in
        target|replay)
            install -m644 config/portage/make.zen3.conf "$root/etc/portage/make.conf"
            printf '\nCPU_FLAGS_X86="%s"\n' "$(cat "$inputs/cpu-flags")" >> "$root/etc/portage/make.conf"
            cp config/portage/package.use/{graphics,nvidia-personal,firefox-personal,personal-apps} "$root/etc/portage/package.use/"
            cp config/portage/package.env/personal "$root/etc/portage/package.env/"
            install -m644 config/portage/package.accept_keywords/personal-apps "$root/etc/portage/package.accept_keywords/"
            install -Dm644 config/portage/package.mask/rust-personal "$root/etc/portage/package.mask/prata-rust"
            install -Dm644 config/portage/env/baseline.conf "$root/etc/portage/env/prata-baseline.conf"
            if [[ $(cat "$inputs/nvidia-policy") == private ]]; then
                printf '=x11-drivers/nvidia-drivers-620.85.02 NVIDIA-2025\n' > "$root/etc/portage/package.license/prata-nvidia"
            else
                printf '\nVIDEO_CARDS="nouveau"\n' >> "$root/etc/portage/make.conf"
            fi
            ;;
        *)
            install -m644 config/portage/make.conf "$root/etc/portage/make.conf"
            printf '\nCPU_FLAGS_X86=""\nVIDEO_CARDS="vmware lavapipe nouveau"\n' >> "$root/etc/portage/make.conf"
            ;;
    esac
    if [[ $mode == signed && $tree =~ ^(target|replay)$ ]]; then
        printf 'sys-apps/systemd boot ukify\nsys-kernel/installkernel systemd -uki -ukify\n' \
            > "$root/etc/portage/package.use/prata-secure-boot"
    fi
    printf "sys-kernel/linux-firmware redistributable bindist -dist-kernel -initramfs\n" > "$root/etc/portage/package.use/prata-firmware"
    printf 'sys-kernel/linux-firmware linux-fw-redistributable\n' > "$root/etc/portage/package.license/prata-firmware"
    printf "\nGRUB_PLATFORMS=\"efi-64 pc\"\n" >> "$root/etc/portage/make.conf"
    printf '\nBINPKG_FORMAT="gpkg"\n' >> "$root/etc/portage/make.conf"
    case "$tree" in
        target|replay|live) printf 'L10N="pt-BR"\n' >> "$root/etc/portage/make.conf" ;;
    esac
    if [[ $mode == uefi ]]; then
        locked_tree=$tree
        if [[ $tree == replay ]]; then locked_tree=target; fi
        python3 build/live-package-lock.py use "$locked_tree" > "$root/etc/portage/package.use/zz-prata-live-lock"
    fi
    printf '%s\n' "$profile" > "$root/etc/prata-profile"
done
