#!/usr/bin/env bash
set -euo pipefail
root=/var/lib/gentoo-performance/rootfs/zen3
[[ $EUID == 0 && $(hostname) == gentoo-builder && -x "$root/bin/bash" ]]
for d in proc sys dev; do mountpoint -q "$root/$d" && { echo "Montagem preexistente: $d" >&2; exit 1; }; done
cleanup() {
  rm -f "$root/tmp/toolchain-check.c" "$root/tmp/toolchain-check.rs" "$root/tmp/toolchain-c32" "$root/tmp/toolchain-c64" "$root/tmp/toolchain-rust"
  for d in dev sys proc; do if mountpoint -q "$root/$d"; then umount -R "$root/$d" || echo "Falha ao desmontar $d" >&2; fi; done
}
trap cleanup EXIT
mount -t proc proc "$root/proc"
mount --rbind /sys "$root/sys"; mount --make-rslave "$root/sys"
mount --rbind /dev "$root/dev"; mount --make-rslave "$root/dev"
printf 'int main(void) { return 0; }\n' > "$root/tmp/toolchain-check.c"
printf 'fn main() { println!("rust-ok"); }\n' > "$root/tmp/toolchain-check.rs"
chroot "$root" /bin/bash -c 'set -e; source /etc/profile; gcc --version | head -1; ld --version | head -1; ldd --version | head -1; rustc --version; /usr/lib/llvm/23/bin/llvm-config --version; gcc -m32 /tmp/toolchain-check.c -o /tmp/toolchain-c32; /tmp/toolchain-c32; gcc -m64 /tmp/toolchain-check.c -o /tmp/toolchain-c64; /tmp/toolchain-c64; rustc /tmp/toolchain-check.rs -o /tmp/toolchain-rust; /tmp/toolchain-rust'
