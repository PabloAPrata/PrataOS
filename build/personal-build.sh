#!/usr/bin/env bash
set -euo pipefail
umask 077
export LC_ALL=C
cd -- "$(dirname -- "$0")/.."
export project=$PWD

die() { printf '%s\n' "$*" >&2; exit 1; }
action=${1:?Informe a fase}
[[ $action =~ ^(preflight|rootfs|plan-packages|packages|kernel|stage4|iso|test|release|promote)$ ]] || die 'Fase inválida'
[[ $EUID == 0 ]] || die 'O build isolado precisa de root e CAP_SYS_ADMIN em uma sessão nativa.'
[[ ${COMMIT:-} =~ ^[0-9a-f]{40}$ ]] || die 'Informe COMMIT com o SHA completo do checkout.'
[[ $(git -c safe.directory="$project" rev-parse HEAD) == "$COMMIT" ]] || die 'COMMIT difere de HEAD.'
[[ -z $(git -c safe.directory="$project" status --porcelain --untracked-files=normal) ]] || die 'Use checkout limpo para vincular a receita ao COMMIT.'
base=$(realpath -e -- "${BUILD_ROOT:?Informe BUILD_ROOT existente em Btrfs}")
[[ $base != / && $base != "$project" && $(stat -f -c %T "$base") == btrfs ]] || die 'BUILD_ROOT deve ser dedicado e estar em Btrfs.'
[[ $(stat -c %u "$base") == 0 && $(stat -c %a "$base") == 700 ]] || die 'BUILD_ROOT deve pertencer a root e ter modo 0700.'
export base
exec 9>"$base/build.lock"
flock -n 9 || die 'Outro build usa BUILD_ROOT.'
mkdir -p "$base"/{runs,candidates,releases}
if [[ $action == promote ]]; then
    exec bash build/promote-personal.sh
fi
if [[ $action == preflight || ( $action == release && -z ${RUN:-} ) ]]; then
    run=$(mktemp -d "$base/runs/${COMMIT:0:12}.XXXXXXXX")
    mkdir "$run/logs" "$run/output" "$run/inputs"
    printf 'RUN=%s\n' "${run##*/}"
else
    [[ ${RUN:-} =~ ^[0-9a-f]{12}\.[[:alnum:]]{8}$ ]] || die 'Informe RUN emitido pelo preflight.'
    run="$base/runs/$RUN"
    [[ -f $run/preflight.ok ]] || die 'Preflight não concluído.'
    [[ $(cat "$run/commit") == "$COMMIT" ]] || die 'RUN pertence a outro COMMIT.'
fi
export run
case "$action" in
    release) phases=(preflight rootfs packages kernel stage4 iso test) ;;
    *) phases=("$action") ;;
esac
for phase in "${phases[@]}"; do
    case "$phase" in
        preflight) script=personal-preflight.sh; prerequisite= ;;
        rootfs) script=personal-rootfs.sh; prerequisite=preflight ;;
        plan-packages|packages) script=build-packages.sh; prerequisite=rootfs ;;
        kernel) script=build-kernel.sh; prerequisite=packages ;;
        stage4) script=build-stage4.sh; prerequisite=kernel ;;
        iso) script=build-media.sh; prerequisite=stage4 ;;
        test) script=check-personal-media.sh; prerequisite=iso ;;
    esac
    [[ ! -e $run/$phase.ok ]] || continue
    [[ -z $prerequisite || -e $run/$prerequisite.ok ]] || die "Execute $prerequisite primeiro."
    [[ ! -e $run/logs/$phase.log ]] || die "Fase $phase interrompida. Preserve o log e inicie outra execução."
    if [[ $phase != preflight ]]; then
        [[ $(df -B1 --output=avail "$base" | tail -1) -ge $((40 * 1024**3)) ]] || die 'Margem de 40 GiB insuficiente.'
    fi
    args=()
    if [[ $phase == plan-packages ]]; then args=(--plan-only); fi
    bash "build/$script" "${args[@]}" 2>&1 | tee "$run/logs/$phase.log"
    touch "$run/$phase.ok"
done
if [[ $action == release ]]; then
    [[ ! -e $base/candidates/${run##*/} ]] || die "Candidato já publicado."
    mv -T -- "$run/output" "$base/candidates/${run##*/}"
    printf 'Candidato verificado estaticamente em %s\n' "$base/candidates/${run##*/}"
fi
