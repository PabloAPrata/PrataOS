#!/usr/bin/env bash
# Shared by the release packager and the Core/Full CLI.

readonly PRATA_CORE_STAGE4=gentoo-prata-core-stage4.tar.zst
readonly PRATA_FULL_STAGE4=gentoo-prata-full-stage4.tar.zst
readonly PRATA_FULL_MIN_BYTES=26843545600 # 25 GiB, including the ESP
readonly PRATA_CORE_NVIDIA=nvidia-k2-595.112.07.tar

prata_core_manifest() {
    local payload=$1 profile=$2 manifest file
    [[ $profile == virtual || $profile == physical || $profile == release ]] || return 1
    [[ -f $payload/SHA256SUMS && ! -L $payload/SHA256SUMS ]] || return 1
    manifest=$(LC_ALL=C awk -v core="$PRATA_CORE_STAGE4" -v full="$PRATA_FULL_STAGE4" -v nvidia="$PRATA_CORE_NVIDIA" -v profile="$profile" '
        NF != 2 || length($1) != 64 || $1 !~ /^[a-f0-9]+$/ { exit 1 }
        $2 != core && $2 != full && $2 != nvidia && $2 != "k0.tar.zst" && $2 != "k1.tar.zst" { exit 1 }
        ++seen[$2] != 1 { exit 1 }
        { print $1 "  " $2 }
        END {
            if ((seen[core] + seen[full]) != 1 || !seen["k0.tar.zst"]) exit 1
            if ((profile == "virtual" || profile == "release") && !seen["k1.tar.zst"]) exit 1
            if ((profile == "physical" || profile == "release") && !seen[nvidia]) exit 1
        }
    ' "$payload/SHA256SUMS") || return 1
    while IFS= read -r file; do
        file=${file#*  }
        [[ -f $payload/$file && ! -L $payload/$file ]] || return 1
    done <<< "$manifest"
    printf '%s\n' "$manifest"
}

prata_core_manifest_digest() {
    local digest
    digest=$(printf '%s\n' "$1" | sha256sum) || return 1
    printf '%s\n' "${digest%% *}"
}

# Resolve the edition from the canonical manifest, never from an environment override.
prata_payload_stage4() {
    LC_ALL=C awk -v core="$PRATA_CORE_STAGE4" -v full="$PRATA_FULL_STAGE4" '
        $2 == core || $2 == full { stage=$2; count++ }
        END { if (count != 1) exit 1; print stage }
    ' <<< "$1"
}

prata_payload_edition() {
    local stage
    stage=$(prata_payload_stage4 "$1") || return 1
    case $stage in
        "$PRATA_CORE_STAGE4") printf 'core\n' ;;
        "$PRATA_FULL_STAGE4") printf 'full\n' ;;
        *) return 1 ;;
    esac
}

prata_payload_capacity() {
    local edition=$1 size=$2
    [[ $size =~ ^[1-9][0-9]{0,18}$ ]] || return 1
    case $edition in
        core) [[ $size -ge 8589934592 ]] ;;
        full) [[ $size -ge $PRATA_FULL_MIN_BYTES ]] ;;
        *) return 1 ;;
    esac
}

prata_core_verify_files() (
    stage=$(prata_payload_stage4 "$2") || exit 1
    cd -- "$1" &&
        sha256sum --strict -c - <<< "$2" &&
        zstd -qt -- "$stage"
)
