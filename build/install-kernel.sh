#!/usr/bin/env bash
set -euo pipefail

# Install an artifact in the running target or in a mounted offline root.
archive=${1:?Informe o caminho do pacote .tar.zst}
target=/
[[ $EUID == 0 && -d /sys/firmware/efi ]]
if [[ $# == 3 && $2 == --offline-root ]]; then
    target=$(realpath -e -- "$3")
    [[ $target != / ]]
    esp=$target/boot
elif [[ $# == 1 ]]; then
    esp=$(bootctl --print-esp-path)
else
    exit 2
fi
[[ $(findmnt -nro FSTYPE --mountpoint "$esp") == vfat ]]
root_uuid=$(findmnt -nro UUID --mountpoint "$target")
[[ $root_uuid =~ ^[[:xdigit:]-]+$ && $(findmnt -nro FSTYPE --mountpoint "$target") == btrfs ]]
root_subvolume=$(findmnt -nro FSROOT --mountpoint "$target")
[[ $root_subvolume =~ ^/[[:alnum:]_@./-]*$ ]]
root_options="root=UUID=$root_uuid rootfstype=btrfs"
if [[ $root_subvolume != / ]]; then
    root_options+=" rootflags=subvol=$root_subvolume"
fi

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
zstd -qdc -- "$archive" | tar -xf - -C "$stage"
(cd "$stage"; sha256sum --strict -c SHA256SUMS)
variant=$(sed -n 's/^variant=//p' "$stage/manifest")
release=$(sed -n 's/^release=//p' "$stage/manifest")
[[ $release =~ ^[0-9][0-9A-Za-z.+_-]+$ ]]
case "$variant" in
    k0) label='Recovery'; [[ $release == *-gentoo-dist-bin ]] ;;
    k1) label='Virtual'; [[ $release == *-gentoo-prata-k1 ]] ;;
    k2) label='Físico'; [[ $release == *-gentoo-prata-k2 ]] ;;
    *) exit 2 ;;
esac

exec 9>/run/prata-install-kernel.lock
flock 9
modules=$stage/usr/lib/modules/$release
[[ -s $modules/modules.order ]]
install -d "${target%/}/usr/lib/modules"
installed=${target%/}/usr/lib/modules/$release
if [[ -e $installed && $variant == k0 && ! -e $installed/.prata-sha256 ]]; then
    # The official binary kernel can already be installed via Portage.
    diff -qr -- "$modules/kernel" "$installed/kernel"
else
    image_hash=$(sha256sum "$stage/boot/vmlinuz" | cut -d' ' -f1)
    printf '%s\n' "$image_hash" > "$modules/.prata-sha256"
    if [[ -e $installed ]]; then
        cmp "$modules/.prata-sha256" "$installed/.prata-sha256"
        diff -qr "$modules" "$installed"
    else
        publish_modules=$(mktemp -d "${target%/}/usr/lib/modules/.prata.XXXXXX")
        cp -a "$modules/." "$publish_modules/"
        mv -T "$publish_modules" "$installed"
    fi
fi
if [[ -d $stage/usr/lib/firmware ]]; then
    install -d "${target%/}/usr/lib/firmware"
    cp -a --update=none "$stage/usr/lib/firmware/." "${target%/}/usr/lib/firmware/"
fi

boot_path=/prata/$variant/$release
entries=$esp/loader/entries
install -d "$esp$boot_path" "$entries"
for file in vmlinuz initramfs.img; do
    install -m644 "$stage/boot/$file" "$esp$boot_path/$file.new"
    mv -f "$esp$boot_path/$file.new" "$esp$boot_path/$file"
done
boot_hashes=${target%/}/usr/lib/prata/boot/$release.sha256
(cd "$stage/boot"; sha256sum vmlinuz initramfs.img) > "$stage/boot.sha256"
install -D -m644 "$stage/boot.sha256" "$boot_hashes.new"
mv -f "$boot_hashes.new" "$boot_hashes"
entry=$entries/prata-$variant.conf
# Keep K0 recovery verbose; normal K1/K2 boot is quiet from the first start.
normal_args='quiet splash loglevel=3 systemd.show_status=error rd.systemd.show_status=error vt.global_cursor_default=0'
diagnostic_args='rd.plymouth=0 plymouth.enable=0 systemd.show_status=1 rd.systemd.show_status=1 loglevel=7'
if [[ $variant == k0 ]]; then normal_args=$diagnostic_args; fi
printf 'title Gentoo Prata K%s %s\nversion %s\nlinux %s/vmlinuz\ninitrd %s/initramfs.img\noptions %s %s rw\n' \
    "${variant#k}" "$label" "$release" "$boot_path" "$boot_path" "$root_options" "$normal_args" > "$entry.new"
mv -f "$entry.new" "$entry"
if [[ $variant == k0 ]]; then
    console=$entries/prata-k0-console.conf
    sed -e '1s/$/ (console initramfs)/' -e 's/ rw$/ ro rd.break=pre-pivot/' "$entry" > "$console.new"
    mv -f "$console.new" "$console"
else
    diagnostic=$entries/prata-$variant-diagnostic.conf
    printf 'title Gentoo Prata K%s %s (diagnostico)\nversion %s\nlinux %s/vmlinuz\ninitrd %s/initramfs.img\noptions %s %s rw\n' \
        "${variant#k}" "$label" "$release" "$boot_path" "$boot_path" "$root_options" "$diagnostic_args" > "$diagnostic.new"
    mv -f "$diagnostic.new" "$diagnostic"
fi
sync
