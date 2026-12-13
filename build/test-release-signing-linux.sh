#!/usr/bin/env bash
# Verify the archived key in RAM, including when it has no passphrase at rest.
set +x
set -euo pipefail
umask 077
fail() { printf '%s\n' "$*" >&2; exit 1; }
status() {
    if [[ ${PRATA_GPG_PROOF_SERIAL:-0} == 1 && -c /dev/ttyS1 ]]; then
        printf '%s\n' "$1" > /dev/ttyS1
    fi
}
report_gpg_error_codes() {
    local code
    while IFS= read -r code; do
        status "PROVA_GPG_ERROR_CODE=$code"
    done < <(awk '$1=="[GNUPG:]" && $2 ~ /^(ERROR|FAILURE)$/ && $4 ~ /^[0-9]+(_[A-Z0-9_]+)?$/ {
        split($4, fields, "_"); if (length(fields[1]) <= 10 && !seen[fields[1]]++) print fields[1]
    }' "$1")
}
[[ -t 0 && -t 2 && $(findmnt -T /run -nro FSTYPE) == tmpfs ]] ||
    fail 'Use um terminal Linux interativo com /run em tmpfs.'
signing_shell=no
if [[ ${!#} == --signing-shell ]]; then
    [[ $EUID == 0 && -t 1 ]] ||
        fail 'Use --signing-shell em um terminal local como root.'
    signing_shell=yes
    set -- "${@:1:$(($# - 1))}"
fi
[[ $# == 2 || $# == 5 ]] ||
    fail 'Argumentos: BACKUP_CIFRADO CHAVEIRO_PUBLICO [BYTES_ALINHADOS CAUDA SHA256] [--signing-shell].'
archive=$(realpath -e -- "$1")
ring=$(realpath -e -- "$2")
[[ -f $ring ]]
tail=''
if [[ $# == 5 ]]; then
    aligned=$3
    tail=$(realpath -e -- "$4")
    expected=$5
    [[ -b $archive && $(blockdev --getro "$archive") == 1 && $aligned =~ ^[1-9][0-9]{1,14}$ &&
        $(blockdev --getsize64 "$archive") == "$aligned" && -f $tail && $(stat -c %s "$tail") -lt 512 ]]
else
    [[ -f $archive ]]
    name=${archive##*/}
    expected=$(awk -v name="$name" '$2==name || $2=="./" name || $2=="*" name {print $1; ++n} END{exit n!=1}' \
        "${archive%/*}/SHA256SUMS")
fi
[[ $expected =~ ^[[:xdigit:]]{64}$ ]]
read_backup() {
    if [[ -n $tail ]]; then
        head -c "$aligned" -- "$archive" || return
        cat -- "$tail"
    else
        cat -- "$archive"
    fi
}
printf '%s\n' 'Conferindo o SHA-256 do backup antes de solicitar a senha.'
status 'PROVA_FASE=SHA256_BACKUP'
actual=$(read_backup | sha256sum)
[[ ${actual%% *} == "${expected,,}" ]] || fail 'SHA-256 do backup divergente.'

if [[ $signing_shell == yes ]]; then
    work=$(mktemp -d /run/prata-signing.XXXXXXXX)
else
    work=$(mktemp -d /run/prata-release-probe.XXXXXXXX)
fi
home=$work/gnupg
decrypt_home=$work/decrypt
mounted=no
cleanup() {
    local result=$?
    if ((result != 0)); then status "PROVA_FALHA_ETAPA=$phase"; fi
    gpgconf --homedir "$home" --kill gpg-agent || true
    gpgconf --homedir "$decrypt_home" --kill gpg-agent || true
    if [[ $mounted == yes ]]; then
        find "$work" -xdev -depth -mindepth 1 -delete || return 1
        if ! umount -- "$work" 2>/dev/null; then
            # The stopped agent can briefly retain a reference to the tmpfs.
            # Its remaining contents were removed before detaching the mount.
            umount --lazy -- "$work" || return 1
            status 'PROVA_TMPFS_DESANEXADO_APOS_LIMPEZA'
        fi
        rmdir -- "$work"
    else
        rm -rf -- "$work"
    fi
}
phase=armazenamento_temporario
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
if [[ $signing_shell == yes ]]; then
    mount -t tmpfs -o mode=0700,size=32m,noswap,nodev,nosuid,noexec tmpfs "$work"
    mounted=yes
fi
install -dm700 "$home" "$decrypt_home" "$home/private-keys-v1.d"
phase=chaveiro_publico
export GPG_TTY
GPG_TTY=$(tty)
fingerprint=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
keygrip=$(gpg --no-options --batch --no-autostart --homedir "$home" --with-colons --with-keygrip --show-keys "$ring" |
    awk -F: -v fp="$fingerprint" '$1=="pub" {++n; primary=1} $1=="sub"{primary=0}
      $1=="fpr" && primary {matchfp=($10==fp)} $1=="grp" && primary && matchfp {print $10; ++m}
      END{exit (n!=1 || m!=1)}')
[[ $keygrip =~ ^[0-9A-F]{40}$ ]]
for config in "$home/gpg-agent.conf" "$decrypt_home/gpg-agent.conf"; do
    printf '%s\n' 'no-allow-external-cache' 'default-cache-ttl 0' 'max-cache-ttl 0' 'pinentry-timeout 600' > "$config"
    if [[ -x /usr/bin/pinentry-tty ]]; then
        printf '%s\n' 'pinentry-program /usr/bin/pinentry-tty' >> "$config"
    fi
done
printf '%s\n' 'Digite a senha do backup somente no Pinentry.'
phase=descriptografia
status 'PROVA_FASE=DESCRIPTOGRAFIA'
export PRATA_PROBE_GPG_HOME="$home" PRATA_PROBE_KEYGRIP="$keygrip"
prefix=var/tmp/prata-inputs
if read_backup |
    gpg --no-options --homedir "$decrypt_home" --no-symkey-cache --status-fd 3 --decrypt \
    3> "$work/decrypt.status" |
    zstd -dc |
    tar --extract --file=- --ignore-zeros --no-wildcards --anchored --no-recursion --to-command='
        set -euC
        umask 077
        [ "$TAR_FILETYPE" = f ] && [ "$TAR_SIZE" -gt 0 ] && [ "$TAR_SIZE" -le 32768 ] || exit 1
        case "$TAR_FILENAME" in
            "var/tmp/prata-inputs/release-signing/private-keys-v1.d/$PRATA_PROBE_KEYGRIP.key")
                output="private-keys-v1.d/$PRATA_PROBE_KEYGRIP.key" ;;
            var/tmp/prata-inputs/signing-test.txt|var/tmp/prata-inputs/signing-test.txt.sig)
                output=${TAR_FILENAME##*/} ;;
            *) exit 1 ;;
        esac
        cat > "$PRATA_PROBE_GPG_HOME/$output"
    ' -- "$prefix/release-signing/private-keys-v1.d/$keygrip.key" "$prefix/signing-test.txt" "$prefix/signing-test.txt.sig"; then
    grep -Fxq '[GNUPG:] DECRYPTION_OKAY' "$work/decrypt.status" || fail 'O GnuPG não confirmou a autenticação do backup.'
else
    pipeline=("${PIPESTATUS[@]}")
    report_gpg_error_codes "$work/decrypt.status"
    printf -v pipeline_status '%s,%s,%s,%s' "${pipeline[@]}"
    status "PROVA_DESCRIPTOGRAFIA_LEITURA_GPG_ZSTD_TAR=$pipeline_status"
    fail 'A autenticação do arquivo cifrado ou a extração seletiva falhou.'
fi
[[ -s $home/private-keys-v1.d/$keygrip.key && -s $home/signing-test.txt && -s $home/signing-test.txt.sig ]]
status 'PROVA_FASE=BACKUP_AUTENTICADO'

verify() {
    gpgv --homedir "$home" --keyring "$ring" --status-fd 1 "$1" "$2" |
        awk -v fp="$fingerprint" '$2=="VALIDSIG" && $3==fp {++ok} END{exit ok!=1}'
}
phase=assinatura_historica
verify "$home/signing-test.txt.sig" "$home/signing-test.txt"
printf 'ASSINATURA_HISTORICA_VERIFICADA %s\n' "$fingerprint"
status 'PROVA_FASE=ASSINATURA_HISTORICA_VERIFICADA'
gpg --no-options --batch --homedir "$home" --import "$ring"
printf 'PrataOS signing probe ' > "$work/probe"
od -An -tx1 -N32 /dev/urandom >> "$work/probe"
phase=assinatura_nova
status 'PROVA_FASE=ASSINATURA_NOVA'
if ! gpg --no-options --homedir "$home" --pinentry-mode default --local-user "$fingerprint!" \
    --status-fd 3 --output "$work/probe.sig" --detach-sign "$work/probe" 3> "$work/sign.status"; then
    report_gpg_error_codes "$work/sign.status"
    code=$(awk '$2 ~ /^(BAD_PASSPHRASE|MISSING_PASSPHRASE|CANCELED_BY_USER|NO_SECKEY)$/ {print $2; exit}' "$work/sign.status")
    status "PROVA_FALHA_GPG=${code:-FALHA_DE_ASSINATURA}"
    exit 1
fi
phase=verificacao_do_desafio
verify "$work/probe.sig" "$work/probe"
printf 'PROVA_ASSINATURA_VERIFICADA %s\n' "$fingerprint"
if [[ $signing_shell == yes ]]; then
    phase=sessao_de_assinatura
    gpgconf --homedir "$decrypt_home" --kill gpg-agent
    rm -rf -- "$decrypt_home"
    printf '%s\n' 'Sessão de assinatura aberta em tmpfs sem swap. Encerre com exit.'
    GNUPGHOME="$home" RELEASE_GNUPGHOME="$home" PRATA_SIGNING_DIR="$work" \
        HISTFILE=/dev/null PS1='prata-signing# ' bash --noprofile --norc -i
fi
