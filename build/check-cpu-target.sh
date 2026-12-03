#!/usr/bin/env bash
# Verificacao conservadora dos recursos de CPU que o GCC pode habilitar em znver3.
set -euo pipefail
flags=$(awk -F: '/^flags[[:space:]]*:/ {print $2; exit}' /proc/cpuinfo)
[[ -n "$flags" ]] || { echo 'Nao foi possivel ler flags da CPU.' >&2; exit 1; }
required=(aes avx avx2 bmi1 bmi2 f16c fma fsgsbase movbe pclmulqdq popcnt rdrand rdseed sha_ni sse4_1 sse4_2 vaes vpclmulqdq xsave xsavec xsaveopt xsaves pku monitor monitorx wbnoinvd)
missing=()
for flag in "${required[@]}"; do [[ " $flags " == *" $flag "* ]] || missing+=("$flag"); done
if ((${#missing[@]})); then
  printf 'Recursos nao expostos: %s\n' "${missing[*]}" >&2
  echo 'Nao autorizar build generico com -march=znver3 sem investigacao adicional.' >&2
  exit 1
fi
echo 'Verificacao inicial aprovada; validar tambem instrucoes e toolchain completas.'
