# PrataOS — Bash Completion para sessões interativas (C02.1, 2026-12-05).
# Declarativa: habilitar bash-completion apenas em shells interativos.
if [[ $- == *i* ]] && [[ -f /usr/share/bash-completion/bash_completion ]]; then
    source /usr/share/bash-completion/bash_completion
fi
