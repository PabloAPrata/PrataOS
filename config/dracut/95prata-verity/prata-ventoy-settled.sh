#!/bin/sh
# Dracut sources this hook. Keep Bash options and failures out of initqueue.
if ! /bin/bash /sbin/prata-ventoy; then
    warn 'PrataOS Ventoy: ISO ainda indisponível ou rejeitada.'
fi
