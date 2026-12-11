#!/usr/bin/env bash
set -euo pipefail
[[ $# -ge 2 ]] || { echo 'Uso: check-kconfig.sh CONFIG FRAGMENTO...' >&2; exit 2; }
[[ -s $1 ]] || { printf 'Kconfig resolvido vazio: %s\n' "$1" >&2; exit 2; }
for file in "$@"; do
    [[ -f $file && -r $file ]] || { printf 'Kconfig ilegível: %s\n' "$file" >&2; exit 2; }
done
exec awk '
    {
        sub(/\r$/, "")
        if (match($0, /^CONFIG_[[:alnum:]_]+=/)) {
            symbol = substr($0, 1, RLENGTH - 1)
            value = substr($0, RLENGTH + 1)
        } else if ($0 ~ /^#[[:space:]]+CONFIG_[[:alnum:]_]+[[:space:]]+is not set[[:space:]]*$/) {
            symbol = $2
            value = "n"
        } else {
            next
        }

        if (ARGV[1] == FILENAME) {
            if (symbol in resolved) {
                printf "%s:%d: símbolo repetido na configuração resolvida: %s\n", FILENAME, FNR, symbol
                mismatch = 1
            }
            resolved[symbol] = value
        } else {
            if (!(symbol in expected)) order[++count] = symbol
            expected[symbol] = value
            origin[symbol] = FILENAME ":" FNR
        }
    }
    END {
        for (i = 1; i <= count; i++) {
            symbol = order[i]
            if (symbol in resolved ? "x" resolved[symbol] == "x" expected[symbol] : expected[symbol] == "n") continue
            actual = symbol in resolved ? resolved[symbol] : "ausente"
            printf "%s: solicitado %s=%s, resolvido: %s\n", origin[symbol], symbol, expected[symbol], actual
            mismatch = 1
        }
        exit mismatch
    }
' "$@"
