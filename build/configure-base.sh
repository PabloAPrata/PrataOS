#!/usr/bin/env bash
# Aplica configuracoes versionadas ao rootfs, sem iniciar servicos no host.
set -euo pipefail
root=/var/lib/gentoo-performance/rootfs/zen3
source_dir=${1:?Informe o diretorio do projeto na Builder}
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x "$root/bin/systemctl" ]]
for file in config/systemd/journal.conf config/network/NetworkManager.conf config/security/nftables.conf; do
  [[ -r "$source_dir/$file" ]]
done
install -d "$root/etc/systemd/journald.conf.d" "$root/etc/NetworkManager/conf.d" "$root/etc/nftables/rules"
install -m 644 "$source_dir/config/systemd/journal.conf" "$root/etc/systemd/journald.conf.d/10-limits.conf"
install -m 644 "$source_dir/config/network/NetworkManager.conf" "$root/etc/NetworkManager/conf.d/10-resolved.conf"
install -m 600 "$source_dir/config/security/nftables.conf" "$root/etc/nftables/rules/main.nft"
ln -sfn /run/systemd/resolve/stub-resolv.conf "$root/etc/resolv.conf"
systemctl --root="$root" enable NetworkManager.service systemd-resolved.service nftables.service
systemctl --root="$root" mask systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online.service systemd-network-generator.service systemd-networkd-varlink.socket systemd-networkd-varlink-metrics.socket systemd-networkd-resolve-hook.socket
