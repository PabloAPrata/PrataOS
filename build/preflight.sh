#!/usr/bin/env bash
# Preflight diagnostico somente leitura para a infraestrutura PrataOS.
# Nao compila, nao monta, nao escreve fora de stdout. Exit 0 = tudo OK
# (ou SKIP esperado fora da Builder); exit 1 = algum FAIL.
set -uo pipefail

full=0
for arg in "$@"; do
    case "$arg" in
        --full) full=1 ;;
        *) printf 'Uso: preflight.sh [--full]\n' >&2; exit 2 ;;
    esac
done

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$project"
fail=0

ok()   { printf 'OK   %s\n' "$1"; }
warn() { printf 'WARN %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; fail=1; }
skip() { printf 'SKIP %s\n' "$1"; }

printf '== PrataOS preflight ==\n'
printf 'projeto: %s\n' "$project"
printf 'host:    %s (uid %s, arch %s)\n' "$(hostname)" "$(id -u)" "$(uname -m)"

# 1. Repositorio Git
if [[ -d .git ]]; then
    ok "repositório Git detectado"
    branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) && ok "branch: $branch" || warn "branch desconhecido"
    head=$(git rev-parse --short HEAD 2>/dev/null) && ok "HEAD: $head"
    dirty=$(git status --porcelain 2>/dev/null)
    if [[ -n $dirty ]]; then
        dirty_count=$(wc -l <<<"$dirty")
        warn "working tree sujo: $dirty_count alterações (esperado no WSL)"
    else
        ok "working tree limpo"
    fi
else
    bad ".git ausente"
fi

# 2. Flags de CPU (check conservador existente)
if bash build/check-cpu-target.sh >/dev/null 2>&1; then
    ok "check-cpu-target.sh: aprovado"
else
    skip "check-cpu-target.sh não aprovado (esperado fora da Builder/físico; não autoriza znver3)"
fi

# 3. Lock do repositório Gentoo
lock=manifests/gentoo-repository.lock
if [[ -s $lock ]]; then
    commit=$(sed -n 's/^snapshot_commit=\([0-9a-f]\{40\}\).*/\1/p' "$lock")
    if [[ -n $commit ]]; then
        ok "gentoo-repository.lock: snapshot $commit"
    else
        bad "gentoo-repository.lock sem snapshot_commit válido"
    fi
else
    bad "manifests/gentoo-repository.lock ausente"
fi

# 4. Artefatos e checksums (somente leitura)
for dir in artifacts/iso artifacts/iso/new.20261205; do
    [[ -d $dir ]] || { skip "diretório de artefatos ausente: $dir"; continue; }
    printf -- '-- %s\n' "$dir"
    if [[ -s $dir/SHA256SUMS ]]; then
        if [[ $full -eq 1 ]]; then
            if (cd "$dir" && sha256sum --strict --check SHA256SUMS >/dev/null 2>&1); then
                ok "SHA256SUMS verificado (hash)"
            else
                bad "SHA256SUMS não corresponde aos arquivos (artefato incompleto/stale)"
            fi
        else
            skip "SHA256SUMS presente (hash omitido; use --full)"
        fi
    else
        skip "SHA256SUMS ausente em $dir"
    fi
    if [[ -s $dir/stage4.sha256 ]]; then
        if [[ $full -eq 1 ]]; then
            if (cd "$dir" && sha256sum --strict --check stage4.sha256 >/dev/null 2>&1); then
                ok "stage4.sha256 verificado (hash)"
            else
                bad "stage4.sha256 não corresponde ao Stage 4"
            fi
        else
            skip "stage4.sha256 presente (hash omitido; use --full)"
        fi
    fi
    for iso in $dir/*.iso; do
        [[ -f $iso ]] || continue
        size=$(stat -c '%s' "$iso")
        ok "ISO presente: $(basename "$iso") ($size bytes)"
    done
done

# 5. Rootfs e Builder (somente leitura; esperado SKIP fora da Builder)
root=/var/lib/gentoo-performance/rootfs/zen3
if [[ -d $root ]]; then
    ok "rootfs presente: $root"
    if [[ -r $root/var/db/repos/gentoo/metadata/timestamp.commit ]]; then
        repo_commit=$(awk '{print $1}' "$root/var/db/repos/gentoo/metadata/timestamp.commit")
        if [[ -n ${commit:-} && $repo_commit == "$commit" ]]; then
            ok "rootfs repo commit == lock ($commit)"
        else
            bad "rootfs repo commit ($repo_commit) != lock (${commit:-?})"
        fi
    else
        skip "timestamp.commit do rootfs ausente"
    fi
    if grep -Eq -- '(-march=znver3|target-cpu=znver3)' "$root/etc/portage/make.conf" 2>/dev/null; then
        warn "rootfs usa znver3 (não autorizado na VM; verificar antes de build)"
    else
        ok "rootfs em flags genéricas"
    fi
else
    skip "rootfs ausente fora da Builder (esperado no WSL)"
fi

# 6. Locks e segurança operacional nos scripts de build
for script in build/build-packages.sh build/build-stage4.sh build/build-media.sh build/build-kernel.sh; do
    if grep -q 'flock' "$script" 2>/dev/null; then
        ok "$script usa flock"
    else
        warn "$script sem flock"
    fi
done

printf '== fim ==\n'
if [[ $fail -ne 0 ]]; then
    printf 'Preflight FALHOU (ver FAIL acima). Não iniciar builds.\n' >&2
    exit 1
fi
printf 'Preflight concluído (SKIP/WARN esperado fora da Builder).\n'
