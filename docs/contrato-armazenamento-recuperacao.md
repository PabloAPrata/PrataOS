# Tarefa 5 — Contrato de armazenamento e recuperação

## Layout e autorização

O modo inicial é instalação limpa em disco vazio. O operador seleciona o
disco inteiro por `/dev/disk/by-id/`, confere modelo, WWN, capacidade
em bytes e o plano. O comando `plan` é somente leitura. O comando
`apply` pede a frase que contém o identificador e a capacidade do
disco. Antes do particionamento, verifica novamente a identidade e se
o disco continua sem partições, assinaturas, montagens e swap ativo.

```bash
bash installer/storage-layout.sh plan /dev/disk/by-id/IDENTIFICADOR
bash installer/storage-layout.sh apply /dev/disk/by-id/IDENTIFICADOR
```

| Partição ou subvolume | Uso |
| --- | --- |
| GPT partição 1 | ESP dedicada de 2 GiB, FAT32, montada em `/boot` |
| GPT partição 2 | Btrfs no restante da capacidade, com subvolumes irmãos |
| `@root` | Sistema, configuração, banco Portage e módulos |
| `@home`, `@games`, `@ai`, `@render` | Dados persistentes em `/home` e `/srv/{games,ai,render}` |
| `@cache` | Cache em `/var/cache`, independente do rollback do sistema |
| `@snapshots` | Pontos de recuperação em `/.snapshots` |
| `@swap` | Reserva em `/swap` com CoW desativado. O layout não cria nem ativa swapfile |

O modo `apply` dá suporte à ESP dedicada deste layout. Dual boot,
LUKS2 e restauração em um SSD substituto exigem seus próprios fluxos.

## Ponto de recuperação

Com o sistema inicializado na versão que será preservada e sem
atualizações em andamento, execute
`installer/storage-recovery.sh checkpoint ROOT_PARTUUID ESP_PARTUUID NOME`.
Os dois argumentos são caminhos completos em `/dev/disk/by-partuuid/`.
O operador confirma o nome e o UUID Btrfs.

O checkpoint reúne um snapshot somente leitura de `@root` e uma
cópia com SHA-256 da ESP dedicada. O manifesto registra UUID do Btrfs,
PARTUUID da ESP, entrada BLS e release do kernel. A rotina exige que
a entrada selecionada no boot corresponda ao padrão gravado na ESP,
que a BLS aponte para o UUID e `@root` corretos e que a versão do
kernel, seus módulos e os hashes do kernel e initramfs coincidam.
`build/install-kernel.sh` grava esses hashes no rootfs após verificar
o pacote de kernel.

Os subvolumes irmãos continuam disponíveis em suas montagens após
o rollback. Um ponto local depende da integridade do disco Btrfs.
Mantenha a cópia externa do sistema, dos dados e dos artefatos de
boot para recuperação após perda do disco.
[Documentação de snapshots Btrfs](https://btrfs.readthedocs.io/en/stable/btrfs-subvolume.html)

## Rollback e recuperação offline

Inicie um ambiente independente e selecione as partições dedicadas
por PARTUUID, com o alvo desmontado. Execute
`installer/storage-recovery.sh restore ROOT_PARTUUID ESP_PARTUUID NOME`.
A rotina abre o Btrfs com `ro,rescue=nologreplay`,
valida o manifesto e todos os hashes da ESP e mostra o plano antes de
pedir confirmação.

Após a confirmação, cria um `@root` gravável a partir do snapshot
e preserva o rootfs deslocado com o nome `@root-abandoned-…`, se
existir. Sincroniza a ESP dedicada com o mesmo ponto, incluindo
systemd-boot, o caminho alternativo UEFI, a entrada BLS, o kernel e
o initramfs. Publica `loader.conf` por último e valida os hashes
antes do reboot. Como Btrfs e FAT32 são sistemas de arquivos distintos,
uma interrupção entre as gravações requer retomar a restauração a
partir do ambiente independente. O snapshot original permanece
disponível para essa repetição.
[Documentação do bootctl](https://www.freedesktop.org/software/systemd/man/261/bootctl.html)

## Ambiente da validação

A Testing usou um VMDK expansível novo de 32 GiB com ESP de 2 GiB e
Btrfs de 30 GiB. O disco de 100 GiB da Testing forneceu o ambiente
independente K0 para recuperação. A fixture instalou os arquivos do
sistema Testing por `rsync`, gerou identidade e chaves de host próprias
e publicou o boot a partir dos pacotes de kernel versionados. O VMDK
de teste inicia sozinho durante a validação do boot.

## Aprovação em 04/12/2026

- [x] **Seleção e instalação limpa.** O operador confirmou o VMDK pelo
  WWN. O disco de 32 GiB ficou como o único disco conectado no primeiro
  boot UEFI, que abriu o K0 e o `@root` na Btrfs. O plano recusou
  o disco original em uso.
- [x] **Atualização.** Após o checkpoint `baseline`, o pacote K1
  publicou seu kernel, initramfs e módulos. A VM inicializou no K1 e
  salvou o checkpoint `candidate`.
- [x] **Rollback.** O K0 do disco independente recusou uma frase de
  confirmação incorreta. Com a confirmação correta, restaurou
  `baseline`. O VMDK voltou a inicializar no K0, com o kernel K1
  ausente do rootfs e da ESP restaurada. O dado escrito em `@home`
  durante a atualização permaneceu disponível.
- [x] **Recuperação.** Mover `@root` e os diretórios de boot para fora
  dos caminhos ativos simulou perda do rootfs, kernel, initramfs e
  bootloader. O K0 independente restaurou `candidate`. O VMDK
  inicializou sozinho no K1, com os SHA-256 do kernel e initramfs
  conferidos e os drivers VMware carregados.

Os pontos `baseline` e `candidate` permanecem no VMDK de teste. Ao
terminar, a VM voltou ao disco original como sistema padrão, com o VMDK
de armazenamento conectado como disco secundário.
