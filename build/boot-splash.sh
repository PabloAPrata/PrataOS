#!/usr/bin/env bash
# O tema Plymouth personalizado foi removido em G02.
printf '%s\n' 'Build de boot legado bloqueado: G04 deve preparar initramfs sem tema personalizado e com novos checksums.' >&2
return 1 2>/dev/null || exit 1
