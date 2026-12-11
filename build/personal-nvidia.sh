#!/usr/bin/env bash
# Shared command and checks for the Personal Performance NVIDIA modules.

prata_nvidia_modules=(nvidia nvidia-drm nvidia-modeset nvidia-uvm nvidia-peermem)

prata_build_nvidia_modules() {
    local nvidia_source=$1 kernel_source=$2 kernel_objects=$3 log=$4
    local -a command=(
        make -C "$nvidia_source" -j14
        ARCH=x86_64 TARGET_ARCH=x86_64 CC=gcc CXX=g++ LD=ld
        "SYSSRC=$kernel_source" "SYSOUT=$kernel_objects" NV_VERBOSE=1 modules
    )
    CFLAGS=-g0 CXXFLAGS=-g0 "${command[@]}" > "$log" 2>&1 || {
        tail -60 "$log" >&2
        return 1
    }
}

prata_check_nvidia_module() {
    local module=$1 version=$2 vermagic=$3 vmlinux=$4
    if [[ ! -f $module || -L $module || $(modinfo -F version "$module") != "$version" ||
        $(modinfo -F vermagic "$module") != "$vermagic" ]]; then
        printf 'Versão ou vermagic NVIDIA divergente: %s\n' "$module" >&2
        return 1
    fi
    # Require both the split BTF and its distilled base to be nonempty.
    if ! readelf -SW "$module" | awk '
        {for (i=1; i+4<=NF; i++) if ($i ~ /^\.BTF(\.base)?$/ && $(i+4) ~ /[1-9a-fA-F]/) found[$i]=1}
        END {exit !(found[".BTF"] && found[".BTF.base"])}
    '; then
        printf 'BTF do módulo ausente ou incompleto: %s\n' "$module" >&2
        return 1
    fi
    pahole -F btf --btf_base="$vmlinux" "$module" > /dev/null || {
        printf 'Não foi possível ler o BTF do módulo com a base do K3: %s\n' "$module" >&2
        return 1
    }
}
