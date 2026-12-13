# Preparar o Gentoo no Fanxiang S660 de 2 TB

O Gentoo de construção fica no Fanxiang S660 de `2.000.398.934.016` bytes, vazio na inspeção de 12/12/2026. O Kingston SNV2S500G fica dedicado ao Windows 11, com sua ESP, MSR e recuperação existentes. A instalação deste host é independente do Calamares, que segue como o único instalador do PrataOS. A compilação e a assinatura aprovadas começam após a prova GPG. A gravação física do Fanxiang, o boot físico e as alterações de UEFI ficam em janelas autorizadas separadamente.

## 1. Preparar os insumos e o retorno ao Windows

1. No Windows elevado, registre o resultado de `Confirm-SecureBootUEFI`, o estado de proteção e a porcentagem de criptografia de `Get-BitLockerVolume -MountPoint C:`, e o SHA-256 dos bytes de `PK`, `KEK`, `db` e `dbx` lidos com `Get-SecureBootUEFI`. Guarde a recuperação do BitLocker offline, se aplicável. Faça uma cópia restaurável do Kingston e de sua ESP, além de uma mídia confiável de recuperação Windows. Mantenha o backup separado do SSD de destino. [Microsoft sobre medições de boot e recuperação do BitLocker](https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/faq)
2. Separe o Stage 3 `stage3-amd64-systemd-20261129T170102Z.tar.xz`, a assinatura `.asc`, o chaveiro Gentoo autenticado, as duas ISOs históricas, `release.gpg`, `original-efi.pem`, o checkout da receita e os seis GPKGs selecionados e seus distfiles. Mantenha os GPKGs locais em quarentena fora desse conjunto. Use um volume de transferência separado montado somente leitura no ambiente de instalação.
3. Prepare uma mídia Live que inicialize com o Secure Boot já configurado. Use a Recovery histórica se o firmware aceitar seu certificado original e o boot for bem-sucedido. A alternativa é uma mídia Live com shim já confiável pelo firmware, verificada pelo manifesto oficial assinado. Em uma inicialização física autorizada, desligue o computador completamente, desconecte o Kingston e use o menu UEFI de boot único. Conserve `SecureBoot=1` e `SetupMode=0`. [Verificação de uma mídia Live alternativa](https://documentation.ubuntu.com/security/software-integrity/image-verification/) · [Secure Boot da mídia alternativa](https://documentation.ubuntu.com/security/security-features/platform-protections/secure-boot/)

Execute as etapas de Linux a partir de um Bash root. Monte o volume de insumos somente leitura. Verifique o manifesto de transporte e extraia o bundle em um diretório de trabalho Linux separado do Fanxiang. Antes de prosseguir, confirme que o commit do checkout é o registrado na preparação dos insumos.

```bash
set -euo pipefail
read -er -p 'Diretório de insumos montado somente leitura: ' inputs
inputs=$(realpath -e -- "$inputs")
(cd "$inputs"; sha256sum --strict --quiet -c SHA256SUMS.transporte)
read -er -p 'Diretório de trabalho Linux para o checkout: ' scratch
git clone --branch codex/calamares-native "$inputs/PrataOS-receita.bundle" "$scratch/PrataOS"
cd "$scratch/PrataOS"
git bundle verify "$inputs/PrataOS-receita.bundle"
grep -Fxq "$(git rev-parse HEAD)" "$inputs/commit-receita.txt"
git log -1 --format='%H %s'
read -er -p 'Caminho /dev/disk/by-id/nvme-* do Fanxiang: ' disk
stage="$inputs/stage3-amd64-systemd-20261129T170102Z.tar.xz"
gentoo_keyring=$(realpath -e "$inputs/gentoo-release.gpg")
bash build/check-fanxiang-host.sh "$disk"
lsblk -d -o NAME,MODEL,SERIAL,TRAN,SIZE,LOG-SEC,PHY-SEC "$disk"
gpgv --keyring "$gentoo_keyring" --status-fd 1 "$stage.asc" "$stage" |
  awk '$2=="VALIDSIG" && ($3=="13EBBDBEDE7A12775DFDB1BABB572E0E2D182910" ||
      $NF=="13EBBDBEDE7A12775DFDB1BABB572E0E2D182910") {++ok} END{exit ok!=1}'
```

### Extrair o snapshot Gentoo autenticado

Use a árvore Gentoo contida na Live histórica. Separe um espaço Linux de trabalho que preserve permissões e links simbólicos, por exemplo após a montagem do novo Btrfs na etapa 2. Verifique o SHA-256 da ISO usando o manifesto fixado no checkout. Em seguida, verifique a assinatura da UKI de origem e o dm-verity antes de extrair a árvore. A entrada `ROOT_HASH` abaixo é a raiz já conferida na linha de comando da UKI histórica. A verificação completa do SHA-256 acima da ISO vincula a raiz ao exemplar auditado.

```bash
repo_checkout=$PWD
read -er -p 'Área de extração em um filesystem Linux: ' linux_scratch
work=$(mktemp -d "$linux_scratch/prata-source.XXXXXXXX")
iso="$inputs/prata-personal-live.iso"
(
  cd "$inputs"
  awk '$2=="prata-personal-live.iso" {print; ++n} END{exit n!=1}' \
    "$repo_checkout/manifests/fc47a513f623.RIUBwCTb-recovery.sha256" | sha256sum --strict -c -
)
xorriso -osirrox on -indev "$iso" -extract /boot/efi.img "$work/efi.img" \
  -extract /LiveOS/squashfs.img "$work/live.squashfs" \
  -extract /LiveOS/squashfs.verity "$work/live.verity"
mcopy -i "$work/efi.img" ::/EFI/BOOT/BOOTX64.EFI "$work/BOOTX64.EFI"
openssl x509 -in "$inputs/original-efi.pem" -outform DER | sha256sum | \
  awk '$1=="47dc758ea0091ce7ebdd02d4f5dcf48bad40c9321344bf7532824bab73da039d" {ok=1} END{exit !ok}'
sbverify --cert "$inputs/original-efi.pem" "$work/BOOTX64.EFI"
ROOT_HASH=d009b969ee52432f4d31c7f06d7f5b7aef9c94c5160e3c0ea4f4aec9c4a3e7c8
veritysetup verify "$work/live.squashfs" "$work/live.verity" "$ROOT_HASH"
unsquashfs -processors 4 -d "$work/extracted" "$work/live.squashfs" var/db/repos/gentoo
GENTOO_REPO="$work/extracted/var/db/repos/gentoo"
read -r snapshot _ < "$GENTOO_REPO/metadata/timestamp.commit"
[[ $snapshot == c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c ]]
```

## 2. Gravar apenas o Fanxiang após confirmação

Na janela física autorizada, crie uma ESP FAT32 de 2 GiB exclusiva do Gentoo. O restante é Btrfs em um único dispositivo, com `@` para raiz, `@build` para `/var/lib/prata-build`, `@snapshots` para `/.snapshots` e `@swap` para `/var/swap`. O arquivo de swap de 32 GiB fica em subvolume próprio. O tipo GPT `8304` identifica a raiz Linux x86-64. Antes de executar o bloco, confirme o serial em bancada e receba a autorização de gravação do Fanxiang. [Btrfs sobre swapfiles e snapshots](https://btrfs.readthedocs.io/en/latest/Swapfile.html) · [Descoberta GPT pelo systemd](https://www.freedesktop.org/software/systemd/man/latest/systemd-gpt-auto-generator.html)

```bash
bash build/check-fanxiang-host.sh "$disk"
read -r -p 'Digite FORMATAR FANXIANG para iniciar a gravação já autorizada: ' confirm
[[ $confirm == 'FORMATAR FANXIANG' ]]
root=/mnt/gentoo
top=$(mktemp -d /mnt/fanxiang-top.XXXXXXXX)
install -d "$root"
if mountpoint -q "$root"; then
  printf '%s\n' 'O ponto /mnt/gentoo já está montado.' >&2
  exit 1
fi
[[ -z $(find "$root" -mindepth 1 -maxdepth 1 -print -quit) ]]
sgdisk --new=1:0:+2GiB --typecode=1:ef00 --change-name=1:GENTOO-ESP \
       --new=2:0:0 --typecode=2:8304 --change-name=2:GENTOO-ROOT "$disk"
partprobe "$disk"
udevadm settle
esp="${disk}-part1"
linux="${disk}-part2"
[[ -b $esp && -b $linux ]]
parent=$(basename "$(realpath "$disk")")
[[ $(lsblk -dnro PKNAME "$esp") == "$parent" && $(lsblk -dnro PKNAME "$linux") == "$parent" ]]
[[ $(lsblk -dnro PARTTYPE "$esp") == c12a7328-f81f-11d2-ba4b-00a0c93ec93b &&
   $(lsblk -dnro PARTTYPE "$linux") == 4f68bce3-e8cd-4db1-96e7-fbcaf984b709 ]]
mkfs.vfat -F 32 -n GENTOOESP "$esp"
mkfs.btrfs -L GENTOO-ROOT "$linux"
mount -o subvolid=5 "$linux" "$top"
for volume in @ @build @snapshots @swap; do btrfs subvolume create "$top/$volume"; done
umount "$top"
rmdir "$top"
mount -o subvol=@,noatime,compress=zstd:3 "$linux" "$root"
tar --extract --preserve-permissions --numeric-owner --xattrs --xattrs-include='*.*' \
    --file "$stage" --directory "$root"
install -d "$root/boot/efi" "$root/var/lib/prata-build" "$root/.snapshots" "$root/var/swap"
mount -o subvol=@build,noatime,compress=zstd:3 "$linux" "$root/var/lib/prata-build"
mount -o subvol=@snapshots,noatime,compress=zstd:3 "$linux" "$root/.snapshots"
mount -o subvol=@swap,noatime "$linux" "$root/var/swap"
mount -o umask=0077,nodev,nosuid "$esp" "$root/boot/efi"
chmod 0700 "$root/var/lib/prata-build" "$root/var/swap"
btrfs filesystem mkswapfile --size 32G "$root/var/swap/swapfile"
swapon "$root/var/swap/swapfile"
root_uuid=$(blkid -s UUID -o value "$linux")
esp_uuid=$(blkid -s UUID -o value "$esp")
cat > "$root/etc/fstab" <<EOF
UUID=$root_uuid / btrfs subvol=@,noatime,compress=zstd:3 0 0
UUID=$root_uuid /var/lib/prata-build btrfs subvol=@build,noatime,compress=zstd:3 0 0
UUID=$root_uuid /.snapshots btrfs subvol=@snapshots,noatime,compress=zstd:3 0 0
UUID=$root_uuid /var/swap btrfs subvol=@swap,noatime 0 0
UUID=$esp_uuid /boot/efi vfat umask=0077,nodev,nosuid 0 2
/var/swap/swapfile none swap sw 0 0
EOF
```

## 3. Configurar e validar o host de construção

Transfira a árvore Gentoo autenticada antes do chroot. Monte os pseudo-filesystems com propagação de retorno desativada e conserve a rede da Live por meio de um `resolv.conf` temporário, se for usar o binhost. Mantenha o perfil amd64 systemd multilib do Stage 3. Um perfil de host diferente só entra após revisar a compatibilidade. As otimizações do Target autenticado e o perfil genérico das mídias vêm dos respectivos insumos. [Gentoo Handbook sobre Stage 3 e chroot](https://emirror.d0a.io/wiki/wiki.gentoo.org/wiki/Handbook_AMD64/Installation/Stage.html)

```bash
install -d "$root/var/db/repos/gentoo" "$root/etc/portage/repos.conf"
rsync -aHAX --numeric-ids "$GENTOO_REPO/" "$root/var/db/repos/gentoo/"
cat > "$root/etc/portage/repos.conf/gentoo.conf" <<'EOF'
[DEFAULT]
main-repo = gentoo
[gentoo]
location = /var/db/repos/gentoo
auto-sync = no
EOF
mount -t proc proc "$root/proc"
for fs in sys dev run; do
  mount --rbind "/$fs" "$root/$fs"
  mount --make-rslave "$root/$fs"
done
install -d "$root/mnt/prata-insumos"
mount --bind "$inputs" "$root/mnt/prata-insumos"
mount -o remount,bind,ro,nodev,nosuid,noexec "$root/mnt/prata-insumos"
printf 'gentoo-prata-build\n' > "$root/etc/hostname"
ln -sfn /usr/share/zoneinfo/America/Sao_Paulo "$root/etc/localtime"
truncate -s 0 "$root/etc/machine-id"
chroot "$root" /bin/bash
```

Após entrar no chroot, rode os comandos abaixo.

```bash
source /etc/profile
passwd
export BUILD_ROOT=/var/lib/prata-build MAKEOPTS=-j14
portageq envvar CHOST ABI_X86
findmnt --target "$BUILD_ROOT"
df -h "$BUILD_ROOT"
swapon --show
test -c /dev/kvm
git clone --branch codex/calamares-native /mnt/prata-insumos/PrataOS-receita.bundle "$BUILD_ROOT/PrataOS"
git -C "$BUILD_ROOT/PrataOS" log -1 --format='%H %s'
```

No chroot, conclua a configuração de rede e contas locais. Para preparar o host com binários autenticados, valide as opções do binhost e execute primeiro `emerge --pretend --usepkgonly --binpkg-respect-use=y --binpkg-changed-deps=y --jobs=1` com as ferramentas selecionadas. Confira `ukify`, `sbsign`, `sbverify`, `sbattach`, `veritysetup`, `xorriso`, `mtools`, `dosfstools`, `squashfs-tools`, `qemu-system-x86_64`, `qemu-img`, OVMF Secure Boot/SMM e `swtpm`. Registre separadamente eventual compilação de ferramentas do host. Deixe pelo menos 180 GiB livres no `BUILD_ROOT` e 40 GiB de margem durante o build. Reproduza a fila aprovada do Calamares no clone autenticado da Live, com `MAKEOPTS="-j14"` e Portage `--jobs=1`. [Fila aprovada e preparação da candidata](reempacotar-target-recuperado.md)

No Gentoo já inicializado, monte o volume de insumos diretamente sob `/mnt/prata-insumos` em leitura exclusiva. Use o checkout em `/var/lib/prata-build/PrataOS` para a fila e o reempacotamento.

## 4. Encerrar e preparar o primeiro boot independente

Enquanto falta uma UKI de host assinada por uma identidade que o firmware físico já aceite, continue no chroot sob a Live confiável. Para o boot independente, prepare uma UKI K0 com os módulos Gentoo assinados da mesma versão e recurso de descoberta da raiz. Valide a assinatura e a correspondência entre a raiz esperada e `PARTUUID` do Fanxiang. Grave apenas na ESP do Fanxiang na janela autorizada. A rota por `EFI/BOOT/BOOTX64.EFI` pode ser selecionada pelo menu de boot único do firmware se ele disponibilizar a entrada. Preserve a rota Windows Boot Manager direta. A inscrição de uma nova identidade na `db` física, mudanças permanentes de BootOrder e a inicialização de homologação física aguardam confirmação própria.

Ao encerrar o chroot, desative apenas o swapfile recém-criado, feche os processos que usam o host e desmonte em ordem inversa. Com a máquina desligada, reconecte o Kingston e confirme primeiro o boot direto do Windows, seu TPM e o BitLocker. A publicação da candidata exige Secure Boot, Calamares, rEFInd e dual boot validados primeiro em VMware e QEMU/OVMF.

```bash
# Fora do chroot, após encerrar os processos do host Gentoo.
sync
swapoff "$root/var/swap/swapfile"
for fs in run dev sys proc; do umount -R "$root/$fs"; done
if mountpoint -q "$root/mnt/prata-insumos"; then umount "$root/mnt/prata-insumos"; fi
for fs in boot/efi var/swap .snapshots var/lib/prata-build; do umount "$root/$fs"; done
umount "$root"
```
