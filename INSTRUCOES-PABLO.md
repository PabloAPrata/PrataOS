# Roteiro do Pablo para a primeira ISO Personal Performance

Este roteiro histórico descreve a primeira candidata para a workstation Gentoo física, com GNOME, GDM, Calamares, GRUB, K0 e K3. A `master` recebeu a árvore da `personal-performance` em `9d455e6`. O backup da linha KDE ficou registrado como `backup/master-before-personal-performance-20261209`. Para preparar um ambiente limpo e gerar as ISOs UEFI com rEFInd, siga o guia atual. [Construção do zero](docs/construir-live.md)

O hardware físico permite coletar as instruções reais do Ryzen 7 5700X e mapear os controladores da máquina. Também fornece as condições para os testes futuros de NVIDIA, áudio, rede e desempenho. Compilar para Zen 3 em uma VM é tecnicamente possível quando as instruções necessárias estão expostas. A compilação nativa simplifica essa conferência. Ganhos e estabilidade serão medidos depois.

> O RUN de 09–10/12/2026 já tinha Target e Live concluídos. Preserve o checkout fixado e retome a partir do estado registrado. A retomada manual usava binários oficiais genéricos na Live e na Recovery. [Diário e critérios de recuperação](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/build-2026-12-09-10.md) · [Plano histórico de dual boot](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/dual-boot-refind.md)

## 1. Entender o que será reconstruído

A execução cria quatro árvores a partir de Stage 3 oficial. `target` é o sistema a instalar, `live` é o ambiente GNOME/Calamares, `recovery` é a recuperação e `replay` confere a reinstalação offline dos binpkgs recém-gerados. O Portage recompila `@world` e as listas de pacotes com `--emptytree --usepkg=n --getbinpkg=n` em target, live e recovery. A primeira etapa também recompila binutils, GCC e glibc. O replay usa exclusivamente os novos binpkgs, em outra árvore e sem rede.

O target usa `-march=znver3 -O2 -pipe`, Rust com `target-cpu=znver3`, multilib e flags detectadas na CPU física. GCC e glibc têm exceções conservadoras em `config/portage/env/baseline.conf`. Live e recovery usam flags genéricas para compatibilidade de boot. Esses perfis fazem parte da primeira referência a medir. LTO, PGO, HZ=1000 e preempção total ficam para builds posteriores comparáveis.

Algumas entradas são binários por definição. A Live usa Firefox-bin e o destino inclui Bitwarden Desktop binário. O firmware também é distribuído como binário. O Stage 3 fornece o ambiente inicial de compilação. O K0 oficial é reutilizado do artefato verificado para Live e recuperação; o K3 e seus módulos NVIDIA, quando selecionados, serão compilados nesta execução. A decisão de substituir aplicações binárias por receitas de fonte exige alterações nas listas e nas verificações da mídia.

## 2. Conferir o ambiente e coletar o inventário

Abra o terminal da sessão Gentoo e execute como usuário Pablo. Os comandos de preparação com `sudo` atuam no host e precisam ser revisados antes da execução. A compilação longa ocorrerá em diretórios próprios.

```bash
cd /home/pabloap/Projects/PrataOS
git status --short --branch
git log -3 --oneline
uname -r
lscpu
free -h
findmnt -T /var/tmp -o TARGET,SOURCE,FSTYPE,OPTIONS
df -h / /home /var/tmp
lsblk -o NAME,MODEL,SIZE,FSTYPE,MOUNTPOINTS
```

O diretório de build deve estar em Btrfs. A última inspeção desta sessão viu aproximadamente 233 GiB disponíveis na partição Gentoo. O preflight exige 180 GiB livres e as fases seguintes exigem 40 GiB de margem. A compilação integral de três árvores pode ultrapassar essa estimativa. Confira o espaço durante o processo e planeje outra área Linux autorizada se necessário. O disco virtual da VM também precisa de capacidade disponível. Os diretórios NTFS Jogos e HD Pablo servem como fontes dos artefatos já existentes.

Instale as ferramentas que faltarem no host. Primeiro revise a simulação do Portage. O comando seguinte usa as versões oferecidas pelo repositório atualmente configurado no host.

```bash
sudo emerge --pretend --verbose --oneshot \
    dev-vcs/git app-misc/tmux net-misc/curl app-crypt/gnupg \
    sec-keys/openpgp-keys-gentoo-release app-portage/cpuid2cpuflags \
    sys-apps/pciutils sys-apps/usbutils sys-apps/dmidecode \
    sys-apps/nvme-cli sys-fs/btrfs-progs sys-boot/efibootmgr \
    dev-util/catalyst sys-fs/squashfs-tools dev-libs/libisoburn \
    sys-kernel/dracut dev-util/pahole sys-boot/grub \
    sys-devel/gcc sys-devel/bc sys-devel/patch sys-apps/kmod dev-libs/glib \
    net-misc/rsync app-arch/tar app-arch/xz-utils app-arch/zstd
```

Depois de conferir a resolução, repita esse comando trocando `--pretend --verbose` por `--ask --verbose`. Confira a presença dos binários exigidos pela receita.

```bash
for cmd in unshare mount chroot gpg gpgv tar rsync zstd dracut lsinitrd \
    gcc g++ ld make bc flex bison readelf pahole xz patch cpuid2cpuflags grub-script-check grub-mkrescue \
    mksquashfs unsquashfs xorriso depmod modinfo glib-compile-schemas; do
    command -v "$cmd" || break
done
sudo unshare --mount --pid --fork --kill-child --propagation private true
sudo unshare --net true
find /usr/share/catalyst -path '*/support/create-iso.sh' -type f
```

Todos os comandos devem existir e os dois testes de namespaces devem terminar com código zero. O GRUB precisa dos alvos `efi-64` e `pc` para gerar as entradas UEFI e BIOS da ISO. Verifique `emerge --info sys-boot/grub` e a presença de `/usr/lib/grub/x86_64-efi` e `/usr/lib/grub/i386-pc`. Se faltarem, ajuste `GRUB_PLATFORMS="efi-64 pc"` na configuração Portage do host e recompile o pacote GRUB. Sua instalação como pacote fornece as ferramentas, enquanto `grub-install` grava um bootloader e pertence ao procedimento de instalação posterior.

Guarde a coleta fora do repositório. Ela contém números de série, UUIDs e outros identificadores.

```bash
AUDIT="$HOME/prata-auditoria-$(date +%Y%m%d-%H%M%S)"
mkdir -m 700 "$AUDIT"
sudo bash build/workstation-inventory.sh "$AUDIT/hardware"
sudo cat "$AUDIT/hardware/status.tsv"
```

O arquivo `status.tsv` registra o código de saída de cada diagnóstico. Um arquivo gerado pode conter uma falha de acesso ou ferramenta ausente. Leia especialmente CPU, PCI, USB, configuração do kernel, firmware e módulos. Como a coleta usa root, o log PipeWire de usuário deve ser complementado pela sessão Pablo.

```bash
journalctl --user -b -u pipewire -u wireplumber --no-pager > "$AUDIT/pipewire-pablo.txt"
```

## 3. Fechar a revisão do K3 antes da compilação longa

O K3 parte do `.config` efetivo do K2, aplica `config/kernel/personal.config`, resolve dependências com `olddefconfig` e registra os diffs K0→K3 e K2→K3. Seu fragmento atual seleciona alguns drivers do PC, mas a cobertura completa e a remoção dos componentes dispensáveis ainda precisam ser auditadas.

Compare o inventário com a matriz histórica do K3. Confira Ryzen/AMD P-State/SMT, IOMMU, NVMe/AHCI/Btrfs, USB xHCI PCI, armazenamento USB/UAS, HID, R8169, Intel IWLWIFI/IWLMVM, Bluetooth Intel, áudio Realtek e HDMI, sensores e firmware. Cada linha precisa ter o dispositivo identificado, o driver, suas dependências e o firmware correspondente. Periféricos desconectados, Bluetooth e portas sem dispositivos também precisam entrar nessa revisão. [Matriz do K3](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/k3.md)

A primeira candidata usará `K3_EXPERIMENT=baseline`, 300 Hz e preempção lazy. A configuração final será arquivada como `k3.config`. Qualquer mudança que sair desta auditoria deve ser feita e commitada antes do preflight. O build interrompe se um símbolo solicitado pelo fragmento não sobreviver a `olddefconfig`. A inspeção dos drivers ainda dependerá de ensaios físicos posteriores.

Na VM, iniciar a Live e o sistema instalado pelo K0 é o caminho inicial. O K3 físico pode precisar de controladores virtuais ausentes da configuração especializada. Preserve essa distinção ao interpretar uma falha de boot K3 na VM.

## 4. Fixar o código e preparar um checkout limpo

A área principal contém `.worktrees/`, que aparece como não rastreada e faz o preflight recusar esse checkout. Vamos preparar uma cópia Git limpa fora dele. Primeiro registre este roteiro e o ajuste de recompilação, além de eventuais alterações aprovadas do K3.

```bash
git diff -- build/build-packages.sh build/personal-kernel.sh
git add -- INSTRUCOES-PABLO.md \
    build/build-packages.sh \
    build/build-stage4.sh \
    build/personal-kernel.sh \
    build/personal-preflight.sh \
    build/personal-rootfs.sh \
    config/builder/make.conf \
    config/portage/make.conf \
    config/portage/make.zen3.conf \
    config/portage/package.accept_keywords/personal-apps \
    config/portage/package.use/nvidia-personal \
    config/services/prata-service-policy.txt \
    packages/gnome-physical.txt \
    config/kernel/k3-hardware.config \
    patches/kernel/x86-znver3-7.3.patch
git diff --cached --check
git commit -m "Documenta build físico integral até a ISO de testes"
git push origin master
```

Se os arquivos já tiverem sido commitados, confira o commit e siga para a cópia de build. Escolha um caminho novo para o clone, mantendo a sessão Pablo como proprietária do checkout.

```bash
CHECKOUT="$HOME/PrataOS-build-$(date +%Y%m%d-%H%M%S)"
git clone --no-hardlinks --branch master /home/pabloap/Projects/PrataOS "$CHECKOUT"
cd "$CHECKOUT"
export COMMIT=$(git rev-parse HEAD)
git status --porcelain
make check
```

A saída de `git status --porcelain` deve estar vazia. `make check` executa as verificações locais. Corrija qualquer falha e prepare um novo commit antes de avançar. Guarde `CHECKOUT` e `COMMIT` no seu registro privado.

## 5. Preparar a área Linux e os insumos

Os blocos seguintes são executados em um shell root persistente. Abra um terminal dedicado, inicie `tmux` para poder desconectar e reconectar, e entre como root. Substitua o caminho do checkout pelo valor exibido na etapa anterior.

```bash
tmux new -s prata-build
sudo -i
set -euo pipefail
umask 077
cd /home/pabloap/PrataOS-build-AAAAMMDD-HHMMSS
export COMMIT=$(git -c safe.directory="$PWD" rev-parse HEAD)
export BUILD_ROOT=/var/tmp/prata-build
install -d -o root -g root -m 700 "$BUILD_ROOT"
install -d -m 700 /var/tmp/prata-inputs
export INPUTS=/var/tmp/prata-inputs
stat -f -c %T "$BUILD_ROOT"
df -h "$BUILD_ROOT"
```

O resultado de `stat` deve ser `btrfs`. Os comandos usam diretórios no filesystem já montado. Um erro encerra este shell por causa de `set -e`; reconecte pelo tmux e recarregue o ambiente quando precisar continuar. Use `Ctrl+B`, depois `D`, para desconectar do tmux. Retorne com `tmux attach -t prata-build`.

### Stage 3 e chave Gentoo

Esta referência de Stage 3 é próxima do snapshot Gentoo fixado pelo projeto. Baixe o arquivo e a assinatura oficial adjacente. A receita valida a assinatura com a chave primária `13EBBDBEDE7A12775DFDB1BABB572E0E2D182910`. Se a assinatura ou a identidade divergirem, interrompa e revise o insumo e o preflight antes de continuar.

```bash
stage_name=stage3-amd64-systemd-20261129T170102Z.tar.xz
stage_url=https://distfiles.gentoo.org/releases/amd64/autobuilds/20261129T170102Z
export STAGE3="$INPUTS/$stage_name"
curl --fail --location --output "$STAGE3" "$stage_url/$stage_name"
curl --fail --location --output "$STAGE3.asc" "$stage_url/$stage_name.asc"
install -d -m 700 "$INPUTS/gentoo-key-home"
gpg --homedir "$INPUTS/gentoo-key-home" --import /usr/share/openpgp-keys/gentoo-release.asc
export GENTOO_KEYRING="$INPUTS/gentoo-release.gpg"
gpg --homedir "$INPUTS/gentoo-key-home" --export > "$GENTOO_KEYRING"
gpgv --keyring "$GENTOO_KEYRING" --status-fd 1 "$STAGE3.asc" "$STAGE3" \
    | tee "$INPUTS/stage3-verification.txt"
xz --test "$STAGE3"
```

Se o arquivo histórico sair do espelho, recupere a mesma versão de uma cópia autenticada ou revise a referência e a compatibilidade do Stage 3 em uma mudança documentada. Registre hash, data e assinatura da versão efetivamente usada. [Diretório oficial consultado](https://distfiles.gentoo.org/releases/amd64/autobuilds/20261129T170102Z/)

### Snapshot Gentoo e kernels de referência

A árvore Gentoo local estava no commit esperado na inspeção desta sessão. A variável abaixo só deve apontar para ela após confirmar a procedência da sincronização autenticada. O preflight compara o identificador do snapshot e calcula hashes do conteúdo.

```bash
export GENTOO_REPO=/var/db/repos/gentoo
cat manifests/gentoo-repository.lock
cat "$GENTOO_REPO/metadata/timestamp.commit"
```

O valor esperado é `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. Caso a árvore esteja em outra revisão, prepare um snapshot separado e autenticado dessa revisão e aponte `GENTOO_REPO` para ele. Evite sincronizar essa árvore durante a preparação do preflight.

Os arquivos K0/K1/K2 foram localizados no volume Jogos. Copie para a área Linux e confira o manifesto antes de usá-los.

```bash
export KERNEL_ARCHIVES="$INPUTS/kernels"
install -d -m 700 "$KERNEL_ARCHIVES"
cp --reflink=auto -- \
    '/run/media/pabloap/Jogos/Code/Projetos/PrataOS/artifacts/kernels/'k{0,1,2}.tar.zst \
    "$KERNEL_ARCHIVES/"
project_path=$PWD
(
    cd "$KERNEL_ARCHIVES"
    sed 's#  artifacts/kernels/#  #' "$project_path/manifests/fase-04-kernels-sha256.txt" \
        | sha256sum --strict -c -
)
```

### Assinatura da candidata

O payload e o manifesto da ISO são assinados. Use uma chave dedicada de teste guardada fora do Git. A chave pública vai para a mídia; a chave privada permanece na área de assinatura. Os comandos seguintes criam uma identidade local quando ainda não houver uma chave adequada. A geração pode pedir senha pelo pinentry.

```bash
export RELEASE_GNUPGHOME="$INPUTS/release-signing"
install -d -m 700 "$RELEASE_GNUPGHOME"
gpg --homedir "$RELEASE_GNUPGHOME" \
    --quick-generate-key 'PrataOS VM Test Build' rsa3072 sign 1y
gpg --homedir "$RELEASE_GNUPGHOME" --list-secret-keys --with-fingerprint
```

Copie o fingerprint completo de 40 dígitos da chave primária listada e exporte apenas sua chave pública. Se já tiver uma chave dedicada, use seu diretório e fingerprint e pule a geração.

```bash
export RELEASE_KEY=COLE_AQUI_O_FINGERPRINT_DE_40_DIGITOS
export RELEASE_KEYRING="$INPUTS/prata-vm-release.gpg"
gpg --homedir "$RELEASE_GNUPGHOME" --export "$RELEASE_KEY" > "$RELEASE_KEYRING"
printf 'teste de assinatura\n' > "$INPUTS/signing-test.txt"
gpg --homedir "$RELEASE_GNUPGHOME" --local-user "$RELEASE_KEY" \
    --detach-sign --output "$INPUTS/signing-test.txt.sig" "$INPUTS/signing-test.txt"
gpgv --keyring "$RELEASE_KEYRING" "$INPUTS/signing-test.txt.sig" "$INPUTS/signing-test.txt"
```

### Perfil da candidata e ambiente reutilizável

A candidata Personal Performance utiliza a política NVIDIA `private`, mantendo K0/Nouveau como opção de inicialização de controle. O perfil `private` acrescenta o userspace proprietário e os módulos open compilados para K3, exigindo leitura e aceitação da licença correspondente antes da seleção. Esse perfil será necessário para os ensaios físicos NVIDIA e para a promoção prevista pelo projeto.

```bash
export NVIDIA_LICENSE=private
export K3_EXPERIMENT=baseline
```

O preflight obtém `CPU_FLAGS_X86` por `cpuid2cpuflags` no processador físico. Deixe a variável ausente para usar essa detecção.

```bash
unset CPU_FLAGS_X86
cpuid2cpuflags
```

Guarde as variáveis para retomar a sessão. Este arquivo permanece privado na área de insumos.

```bash
{
    printf 'cd %q\n' "$PWD"
    for name in COMMIT BUILD_ROOT INPUTS STAGE3 GENTOO_KEYRING GENTOO_REPO \
        KERNEL_ARCHIVES RELEASE_KEY RELEASE_KEYRING RELEASE_GNUPGHOME \
        NVIDIA_LICENSE K3_EXPERIMENT; do
        printf 'export %s=%q\n' "$name" "${!name}"
    done
} > "$INPUTS/build.env"
chmod 600 "$INPUTS/build.env"
```

## 6. Executar o preflight e guardar o RUN

Use as fases individualmente nesta primeira construção para revisar os resultados entre etapas. O wrapper da receita verifica checkout limpo, commit, espaço e lock. Ele registra logs e cria um marcador `.ok` somente quando a fase termina com sucesso.

```bash
set -o pipefail
make preflight | tee "$INPUTS/preflight-session.log"
export RUN=$(sed -n 's/^RUN=//p' "$INPUTS/preflight-session.log" | head -n 1)
test -n "$RUN"
test -f "$BUILD_ROOT/runs/$RUN/preflight.ok"
printf 'export RUN=%q\n' "$RUN" >> "$INPUTS/build.env"
export RUN_DIR="$BUILD_ROOT/runs/$RUN"
cat "$RUN_DIR/inputs/cpu-flags"
cat "$RUN_DIR/inputs/k3-experiment" "$RUN_DIR/inputs/nvidia-policy"
```

Esse resultado fixa os insumos da execução. Guarde o identificador RUN. Para retomar outro terminal root, use `source /var/tmp/prata-inputs/build.env` e recalcule `RUN_DIR="$BUILD_ROOT/runs/$RUN"`.

## 7. Criar os rootfs e recompilar os pacotes

```bash
make rootfs RUN="$RUN"
cat "$RUN_DIR/roots/target/etc/portage/make.conf"
cat "$RUN_DIR/roots/target/etc/portage/package.env/personal"
cat "$RUN_DIR/roots/live/etc/portage/make.conf"
make packages RUN="$RUN"
```

A etapa de pacotes pode levar muitas horas. `MAKEOPTS=-j14` limita o paralelismo interno e `emerge --jobs=1` mantém um pacote principal por vez. Os 16 threads do Ryzen também atendem o desktop, E/S e processos auxiliares. Compilações de Rust, LLVM e navegadores podem consumir bastante RAM. Acompanhe espaço, memória e temperatura antes de aumentar concorrência.

Em outro terminal, acompanhe o log e os recursos. Substitua o RUN pelo identificador guardado.

```bash
sudo tail -f /var/tmp/prata-build/runs/SEU_RUN/logs/packages.log
free -h
df -h /var/tmp/prata-build
```

Na automação original, a fase primeiro simula a resolução, reconstrói a toolchain, testa executáveis 32/64 bits, recompila o conjunto completo e tenta instalar os binpkgs novos no replay offline. O RUN atual fez retomadas manuais; não usar o comando acima nesse RUN. Os binários externos das mídias precisam de proveniência e limpeza de caches próprias. Só avance com `packages.ok`, conferência dos CPVs target/replay e ausência de erros na fase.

```bash
test -f "$RUN_DIR/packages.ok"
diff -u "$RUN_DIR/target.cpvs" "$RUN_DIR/replay.cpvs"
wc -l "$RUN_DIR/output/"*-packages.tsv
```

Se houver ciclo Rust/toolchain, máscara ou conflito USE, preserve o log e corrija a receita em um novo commit. A versão do snapshot permanece fixada durante a execução. As exceções por pacote devem ficar versionadas para reconstruir a mesma configuração.

## 8. Compilar K3 e revisar os resultados

```bash
make kernel RUN="$RUN"
cat "$RUN_DIR/output/kernel.txt"
cat "$RUN_DIR/kernel/unresolved"
grep -m 3 -- ' -march=znver3' "$RUN_DIR/logs/kbuild.log"
less "$RUN_DIR/output/k2-to-k3.diff"
less "$RUN_DIR/output/k3.config"
```

`unresolved` deve estar vazio, o release deve começar com `7.3.7-gentoo-prata-k3-baseline-` e o log Kbuild deve registrar `-march=znver3`. Revise o `.config` resolvido contra a matriz de hardware. Em `private`, o script compila módulos NVIDIA contra a mesma árvore e confere versão/vermagic. Guarde os diffs e a configuração junto dos resultados.

Uma falha de patch, Kconfig ou compilação é um bloqueio a resolver antes de empacotar. A presença de um símbolo no fragmento e um build bem-sucedido são evidências diferentes da comprovação do dispositivo em funcionamento.

A preparação deste roteiro corrigiu a troca do caminho da fonte no comando Kbuild da variante com patch Zen 3. A receita agora atualiza o argumento posterior a `-C`, preservando essa opção do Make. A compilação real ainda precisa confirmar o resultado.

## 9. Gerar Stage 4 e ISO

```bash
make stage4 RUN="$RUN"
cat "$RUN_DIR/output/build.txt"
ls -lh "$RUN_DIR/output/"
make iso RUN="$RUN"
make test RUN="$RUN"
```

O Stage 4 recebe configuração de idioma/teclado/mouse, serviços, K0/K3 e initramfs, com identidade de máquina preparada para a instalação. O pipeline preserva binpkgs na saída e retira caches do sistema a distribuir. A ISO Live incorpora o payload SquashFS assinado e o Calamares. A ISO Recovery usa K0 e ferramentas de reparo.

`make test` confere assinatura, SHA-256, entradas BIOS/UEFI e arquivos obrigatórios. O sucesso autoriza iniciar os ensaios de VM previstos nesta rodada. O relatório ainda precisa registrar os resultados do boot e da instalação.

```bash
test -f "$RUN_DIR/test.ok"
(
    cd "$RUN_DIR/output"
    gpgv --keyring "$RELEASE_KEYRING" SHA256SUMS.sig SHA256SUMS
    sha256sum --strict -c SHA256SUMS
)
```

Publique a saída no diretório de candidatas com o mesmo RUN. O wrapper reconhece as fases já concluídas e move a pasta de saída ao final.

```bash
make release RUN="$RUN"
export CANDIDATE="$BUILD_ROOT/candidates/$RUN"
ls -lh "$CANDIDATE/prata-personal-live.iso" "$CANDIDATE/prata-personal-recovery.iso"
```

Os artefatos incluem `prata-personal-stage4.tar.zst`, `target.squashfs`, `binpkgs/`, `k3.tar.zst`, `k3.config`, manifestos, hashes e as duas ISOs. Após essa publicação, consulte os arquivos em `candidates/$RUN`; os logs continuam em `runs/$RUN/logs`.

## 10. Preparar a entrega para os testes na VM

Verifique novamente o conjunto no caminho final.

```bash
(
    cd "$CANDIDATE"
    gpgv --keyring "$RELEASE_KEYRING" SHA256SUMS.sig SHA256SUMS
    sha256sum --strict -c SHA256SUMS
)
```

Para dar acesso ao usuário Pablo sem alterar as permissões privadas do build, copie as ISOs para um diretório novo na home e confira as somas. Os arquivos privados de assinatura ficam na área de insumos.

```bash
VM_MEDIA="/home/pabloap/PrataOS-VM-$RUN"
install -d -o pabloap -g pabloap -m 700 "$VM_MEDIA"
install -o pabloap -g pabloap -m 600 \
    "$CANDIDATE/prata-personal-live.iso" \
    "$CANDIDATE/prata-personal-recovery.iso" "$VM_MEDIA/"
sha256sum "$CANDIDATE/"prata-personal-{live,recovery}.iso
sha256sum "$VM_MEDIA/"prata-personal-{live,recovery}.iso
```

As somas de cada origem/destino devem coincidir. Encerre o shell root com `exit`. No próximo terminal Pablo, prepare o hypervisor. O repositório fornece `tests/personal/boot-vm.sh` para QEMU. Confira QEMU, `qemu-img`, OVMF e acesso a `/dev/kvm` antes de iniciar os testes. Se faltarem, revise a instalação dos pacotes Gentoo `app-emulation/qemu` e `sys-firmware/edk2-ovmf` e as permissões de virtualização.

O comando de início da rodada, depois dessas conferências, será o seguinte. Preencha o RUN, use um diretório novo e execute na sessão gráfica Pablo.

```bash
cd /home/pabloap/PrataOS-build-AAAAMMDD-HHMMSS
export OVMF_CODE=/usr/share/edk2-ovmf/OVMF_CODE.fd
export OVMF_VARS=/usr/share/edk2-ovmf/OVMF_VARS.fd
bash tests/personal/boot-vm.sh uefi \
    /home/pabloap/PrataOS-VM-SEU_RUN/prata-personal-live.iso \
    /home/pabloap/PrataOS-QA-SEU_RUN
```

Esse helper cria disco qcow2 de 50 GiB, cópia de variáveis UEFI e VM offline com 4 vCPU/6 GiB. Para validar instruções Zen 3 com aceleração KVM, revise a CPU virtual selecionada pelo helper (`-cpu max`) e prefira expor o processador físico com `-cpu host` ao usar KVM. A mudança deve ser registrada antes de executar uma nova rodada. O primeiro boot instalado deve usar K0. Os testes seguintes cobrem instalação offline pelo Calamares, boot sem ISO, GDM/GNOME, aplicativos, atualização por binpkgs e recuperação. [Protocolo histórico de QA](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/qa.md)

## 11. Retomada, falhas e limites da candidata

Se uma fase terminar normalmente, o mesmo RUN permite seguir para a próxima. O RUN atual é exceção recuperada manualmente sob lock; consulte o diário e não crie marcadores de sucesso antes de completar e revisar todos os gates equivalentes. Se uma fase for interrompida e deixar seu log sem marcador `.ok`, o wrapper exige uma nova execução. Preserve a árvore interrompida e seus logs para diagnóstico. Depois da correção e do commit, remova `RUN` do ambiente e inicie outro preflight. Confira espaço antes de duplicar árvores. O arquivo `build.env` será atualizado com o novo commit e RUN.

Ao final, registre commit, RUN, versão do Stage 3, snapshot, toolchain, configuração K3, política NVIDIA, hashes e localização dos logs. Registre os testes realmente executados e os pendentes. A candidata de VM ainda depende dos ensaios físicos de NVIDIA, Wi-Fi, Bluetooth, áudio, sensores, USB e desempenho. A promoção assinada vem depois do QA previsto pelo projeto.

A árvore GNOME importada para a master usa as entradas GRUB existentes na receita. A personalização Plymouth/Xenon da antiga linha KDE está preservada no backup e ainda precisa de integração nesta base GNOME se for incluída na próxima candidata. O build descrito aqui deve ser avaliado conforme o conteúdo efetivo do commit escolhido.

Este documento foi preparado por inspeção do código e dos caminhos acessíveis em 09/12/2026. Sua criação e os checks locais do ajuste de recompilação constituem a execução desta tarefa. Download de insumos, instalação de dependências, geração de chaves, compilação integral, geração de ISO e boot de VM são etapas a executar seguindo o roteiro.

## Verificação adicional: relógio do sistema

Antes do preflight, confirme o fuso horário e a sincronização NTP:

```bash
timedatectl status
sudo systemctl enable --now systemd-timesyncd.service
sudo timedatectl set-ntp true
timedatectl timesync-status
```

O relógio deve estar sincronizado antes do build.
Para a workstation Pablo, o fuso esperado é America/Sao_Paulo.
