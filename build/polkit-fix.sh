#!/usr/bin/env bash
# Shared functions; source from authorized Builder scripts, not a standalone entrypoint.
prata_polkit_check_versions() {
    local root=$1
    [[ -d $root/var/db/pkg/sys-auth/polkit-126-r3 &&
       -d $root/var/db/pkg/sys-auth/polkit-qt-0.201.1 &&
       -d $root/var/db/pkg/kde-plasma/polkit-kde-agent-6.7.6 ]] || {
        echo 'Polkit: versões diferentes do conjunto homologado; revisar patches.' >&2
        return 1
    }
}

prata_polkit_install_patches() {
    local project=$1 root=$2 patch hash
    prata_polkit_check_versions "$root" || return
    while read -r hash patch; do
        printf '%s  %s\n' "$hash" "$project/config/portage/patches/$patch" |
            sha256sum --strict -c - || return
        install -D -m644 "$project/config/portage/patches/$patch" \
            "$root/etc/portage/patches/$patch" || return
    done <<'PATCHES'
a8ee7fb9cccd1346770068b5012ecbc674e825804af9fd5ef8089a71b4fadf99 sys-auth/polkit-qt-0.201.1/0001-explicit-user-cancellation.patch
d4d7e5876e314ab1e36a95a81a9d190c7d7ff3b4452aa5846b1884a01034aee9 kde-plasma/polkit-kde-agent-6.7.6/0001-propagate-dialog-dismissal.patch
PATCHES
}

prata_polkit_verify_binaries() {
    local root=$1 lib=usr/lib64/libpolkit-qt6-agent-1.so.1.201.1
    local agent=usr/libexec/polkit-kde-authentication-agent-1
    local symbols deps
    [[ -f $root/$lib && ! -L $root/$lib && -x $root/$agent && ! -L $root/$agent ]] || return 1
    symbols=$(nm -D -C --defined-only "$root/$lib") || return
    grep -F 'PolkitQt1::Agent::AsyncResult::setCancelled()' <<< "$symbols" || return
    symbols=$(nm -D -C --undefined-only "$root/$agent") || return
    grep -F 'PolkitQt1::Agent::AsyncResult::setCancelled()' <<< "$symbols" || return
    deps=$(chroot "$root" env LC_ALL=C ldd -r "/$agent" 2>&1) || return
    if grep -E 'not found|undefined symbol' <<< "$deps"; then return 1; fi
    [[ $(chroot "$root" readlink -f /usr/lib64/libpolkit-qt6-agent-1.so.1) == /$lib ]] || return 1
}

prata_polkit_build() {
    local project=$1 root=$2 atom
    prata_polkit_install_patches "$project" "$root" || return
    # Always compile from source, in order. Old same-version binpkgs are not evidence.
    for atom in =sys-auth/polkit-qt-0.201.1 =kde-plasma/polkit-kde-agent-6.7.6; do
        chroot "$root" env MAKEOPTS=-j6 emerge --oneshot --buildpkg \
            --usepkg=n --getbinpkg=n --nodeps "$atom" || return
    done
    prata_polkit_verify_binaries "$root" || return
    install -d "$root/usr/share/prata" || return
    (cd "$root" && sha256sum \
        etc/portage/patches/sys-auth/polkit-qt-0.201.1/0001-explicit-user-cancellation.patch \
        etc/portage/patches/kde-plasma/polkit-kde-agent-6.7.6/0001-propagate-dialog-dismissal.patch \
        usr/lib64/libpolkit-qt6-agent-1.so.1.201.1 \
        usr/libexec/polkit-kde-authentication-agent-1 > usr/share/prata/polkit-fix.sha256) || return
}

# Only for the QA live root extracted from the pinned original Stage 4.
# Never apply to the signed /prata payload or to an installed production rootfs.
prata_polkit_overlay_qa() {
    local root=$1 bundle=$2 tmp=$3
    local lib=usr/lib64/libpolkit-qt6-agent-1.so.1.201.1
    local agent=usr/libexec/polkit-kde-authentication-agent-1
    prata_polkit_check_versions "$root" || return
    printf '%s  %s\n' 1ab1c44fa375131a435c94f808847e401cea2148da81741e8d094aaf0c135f9d "$bundle" |
        sha256sum --strict -c - || return
    # Extract contents to fixed names; do not extract archive paths as root.
    tar -xOzf "$bundle" "$lib" > "$tmp/polkit-agent.so" || return
    tar -xOzf "$bundle" "$agent" > "$tmp/polkit-agent" || return
    (cd "$tmp" && sha256sum --strict -c - <<'HASHES'
d8d17ccd7a94eede7490a03d33c93054acd7c2f3faf79ad09561b5777e4375a9  polkit-agent.so
2772ee80220791589efe12ddaa479275682ad1c7f4f86a781708a38bc8a2d975  polkit-agent
HASHES
    ) || return
    [[ -f $root/$lib && ! -L $root/$lib && -f $root/$agent && ! -L $root/$agent ]] || return 1
    install -m755 "$tmp/polkit-agent.so" "$root/$lib" || return
    install -m755 "$tmp/polkit-agent" "$root/$agent" || return
    prata_polkit_verify_binaries "$root" || return
    install -d "$root/usr/share/prata" || return
    (cd "$root" && sha256sum "$lib" "$agent" > usr/share/prata/polkit-qa-overlay.sha256) || return
    printf '%s\n' 'QA only: binary overlay on original Stage 4; Portage VDB not remerged; signed payload unchanged.' \
        > "$root/usr/share/prata/polkit-qa-overlay.txt"
}
